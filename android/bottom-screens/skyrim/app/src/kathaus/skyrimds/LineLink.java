package kathaus.skyrimds;

import java.io.BufferedReader;
import java.io.File;
import java.io.IOException;
import java.io.InputStreamReader;
import java.io.OutputStream;
import java.nio.charset.StandardCharsets;
import java.util.concurrent.LinkedBlockingQueue;

/** Keeps the link to the game open and passes whole lines on. */
final class LineLink {
    interface Listener {
        void connected(boolean connected);

        void line(String line);
    }

    interface Finder {
        File find();
    }

    private static final String HELLO = "HELLO SKYRIMDS/1";

    private final Finder finder;
    private final Listener listener;
    private final LinkedBlockingQueue<String> outgoing = new LinkedBlockingQueue<>(16);
    private volatile boolean running = true;
    private volatile boolean linked;

    LineLink(Finder finder, Listener listener) {
        this.finder = finder;
        this.listener = listener;
        start(this::serve, "SkyrimDS-link");
    }

    boolean send(String line) {
        return linked && outgoing.offer(line);
    }

    void stop() {
        running = false;
    }

    private void serve() {
        while (running) {
            File folder = finder.find();
            if (folder == null) {
                pause(3000);
                continue;
            }
            try (FileLink link = new FileLink(folder)) {
                while (running) {
                    if (link.accept(3000)) stream(link);
                }
            } catch (IOException error) {
                pause(3000);
            }
        }
    }

    private void stream(FileLink link) throws IOException {
        outgoing.clear();
        Thread writer = null;
        try {
            BufferedReader reader = new BufferedReader(new InputStreamReader(link.input(), StandardCharsets.UTF_8), 1 << 16);
            if (!HELLO.equals(reader.readLine())) return;
            linked = true;
            listener.connected(true);
            OutputStream output = link.output();
            writer = start(() -> write(output), "SkyrimDS-send");
            for (String line; running && (line = reader.readLine()) != null; ) listener.line(line);
        } catch (IOException ignored) {
            // The game closed or was stopped; serve() waits for the next one.
        } finally {
            linked = false;
            if (writer != null) writer.interrupt();
            listener.connected(false);
            link.drop();
        }
    }

    private void write(OutputStream output) {
        try {
            while (linked) output.write((outgoing.take() + "\n").getBytes(StandardCharsets.UTF_8));
        } catch (IOException | InterruptedException ignored) {
            // The reader notices the same end of the link.
        }
    }

    private static Thread start(Runnable work, String name) {
        Thread thread = new Thread(work, name);
        thread.setDaemon(true);
        thread.start();
        return thread;
    }

    private static void pause(long ms) {
        try {
            Thread.sleep(ms);
        } catch (InterruptedException stopped) {
            Thread.currentThread().interrupt();
        }
    }
}
