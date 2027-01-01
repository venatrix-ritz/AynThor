package kathaus.skyrimds;

import java.io.Closeable;
import java.io.File;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.io.RandomAccessFile;
import java.nio.ByteBuffer;
import java.nio.ByteOrder;

/** The companion's end of the two shared files described in native/link.h. */
final class FileLink implements Closeable {
    private static final int MAGIC = 0x314B4C46;
    private static final int HEADER_BYTES = 4096;
    private static final int GAME_RING = 1 << 20;
    private static final int APP_RING = 1 << 16;
    private static final long PEER_TIMEOUT_MS = 6000;
    private static final long BEAT_MS = 250;

    private static final class Header {
        int session, peer, written, read, beat;

        int sum() {
            return MAGIC ^ (session * 3) ^ (peer * 5) ^ (written * 7) ^ (read * 11) ^ (beat * 13);
        }
    }

    /** Two open links would overwrite each other's header, and the game would see its companion vanish. */
    private static volatile FileLink latest;

    private final RandomAccessFile app;
    private final RandomAccessFile game;
    private final Header own = new Header();
    private Header peer = new Header();
    private long peerSeenAt;
    private long publishedAt;
    private boolean linked;
    private int endedSession;

    FileLink(File gameFolder) throws IOException {
        File folder = new File(gameFolder, "SkyrimDS");
        if (!folder.isDirectory() && !folder.mkdirs()) throw new IOException("No access to " + folder);
        app = new RandomAccessFile(new File(folder, "app.link"), "rw");
        try {
            game = new RandomAccessFile(new File(folder, "game.link"), "rw");
        } catch (IOException error) {
            app.close();
            throw error;
        }
        if (app.length() < HEADER_BYTES + APP_RING) app.setLength(HEADER_BYTES + APP_RING);
        own.session = (int) System.nanoTime() | 1;
        latest = this;
        publish();
    }

    /** Announces the companion and waits up to waitMs for the game to open a stream. */
    synchronized boolean accept(long waitMs) throws IOException {
        long until = now() + waitMs;
        while (now() < until) {
            if (now() - publishedAt >= BEAT_MS) publish();
            Header next = readPeer();
            if (next != null && next.peer == own.session && next.session != endedSession) {
                own.peer = next.session;
                own.written = 0;
                own.read = 0;
                peer = next;
                peerSeenAt = now();
                linked = true;
                publish();
                return true;
            }
            pause(100);
        }
        return false;
    }

    InputStream input() {
        return new InputStream() {
            @Override
            public int read() throws IOException {
                byte[] one = new byte[1];
                return read(one, 0, 1) < 0 ? -1 : one[0] & 0xFF;
            }

            @Override
            public int read(byte[] target, int offset, int length) throws IOException {
                if (length == 0) return 0;
                for (;;) {
                    synchronized (FileLink.this) {
                        if (!alive()) return -1;
                        int waiting = peer.written - own.read;
                        if (waiting < 0 || waiting > GAME_RING) return -1;
                        if (waiting > 0) {
                            int at = own.read & (GAME_RING - 1);
                            int part = Math.min(length, Math.min(waiting, GAME_RING - at));
                            game.seek(HEADER_BYTES + at);
                            game.readFully(target, offset, part);
                            own.read += part;
                            publish();
                            return part;
                        }
                    }
                    pause(15);
                }
            }
        };
    }

    OutputStream output() {
        return new OutputStream() {
            @Override
            public void write(int value) throws IOException {
                write(new byte[] {(byte) value}, 0, 1);
            }

            @Override
            public void write(byte[] source, int offset, int length) throws IOException {
                while (length > 0) {
                    synchronized (FileLink.this) {
                        if (!alive()) throw new IOException("The game closed the link");
                        int space = APP_RING - (own.written - peer.read);
                        int at = own.written & (APP_RING - 1);
                        int part = Math.min(length, Math.min(space, APP_RING - at));
                        if (part > 0) {
                            app.seek(HEADER_BYTES + at);
                            app.write(source, offset, part);
                            own.written += part;
                            publish();
                            offset += part;
                            length -= part;
                            continue;
                        }
                    }
                    pause(5);
                }
            }
        };
    }

    /** Ends the current stream; accept() may open the next one. */
    synchronized void drop() throws IOException {
        linked = false;
        endedSession = own.peer;
        own.peer = 0;
        publish();
    }

    @Override
    public synchronized void close() throws IOException {
        linked = false;
        try {
            app.close();
        } finally {
            game.close();
        }
    }

    private boolean alive() throws IOException {
        if (!linked) return false;
        if (now() - publishedAt >= BEAT_MS) publish();
        Header next = readPeer();
        if (next != null) {
            if (next.session != own.peer || next.peer != own.session) return false;
            if (next.beat != peer.beat) peerSeenAt = now();
            peer = next;
        }
        return now() - peerSeenAt < PEER_TIMEOUT_MS;
    }

    private Header readPeer() throws IOException {
        byte[] raw = new byte[28];
        game.seek(0);
        int done = 0;
        while (done < raw.length) {
            int part = game.read(raw, done, raw.length - done);
            if (part < 0) return null;
            done += part;
        }
        ByteBuffer data = ByteBuffer.wrap(raw).order(ByteOrder.LITTLE_ENDIAN);
        if (data.getInt() != MAGIC) return null;
        Header header = new Header();
        header.session = data.getInt();
        header.peer = data.getInt();
        header.written = data.getInt();
        header.read = data.getInt();
        header.beat = data.getInt();
        return data.getInt() == header.sum() ? header : null;
    }

    private void publish() throws IOException {
        if (latest != this) throw new IOException("Replaced by a newer link");
        own.beat++;
        ByteBuffer data = ByteBuffer.allocate(28).order(ByteOrder.LITTLE_ENDIAN);
        data.putInt(MAGIC).putInt(own.session).putInt(own.peer).putInt(own.written)
                .putInt(own.read).putInt(own.beat).putInt(own.sum());
        app.seek(0);
        app.write(data.array());
        publishedAt = now();
    }

    private static long now() {
        return System.nanoTime() / 1_000_000;
    }

    private static void pause(long ms) throws IOException {
        try {
            Thread.sleep(ms);
        } catch (InterruptedException stopped) {
            Thread.currentThread().interrupt();
            throw new IOException("Stopped");
        }
    }
}
