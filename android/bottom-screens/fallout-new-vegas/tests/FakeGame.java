import java.io.*; import java.nio.*; import java.nio.charset.StandardCharsets;
/** Plays the plugin's part of the file link inside Android. */
public class FakeGame {
    static final int MAGIC = 0x314B4C46, HEAD = 4096, GAME = 1 << 20, APP = 1 << 16;
    static RandomAccessFile game, app; static int[] own = new int[5], peer = new int[5];
    static int[] read(RandomAccessFile f) throws IOException { byte[] b = new byte[28]; f.seek(0); if (f.read(b) < 28) return null; IntBuffer i = ByteBuffer.wrap(b).order(ByteOrder.LITTLE_ENDIAN).asIntBuffer(); int[] v = new int[7]; i.get(v);
        return v[0] == MAGIC && v[6] == sum(v[1], v[2], v[3], v[4], v[5]) ? new int[] {v[1], v[2], v[3], v[4], v[5]} : null; }
    static int sum(int s, int p, int w, int r, int b) { return MAGIC ^ s * 3 ^ p * 5 ^ w * 7 ^ r * 11 ^ b * 13; }
    static void publish() throws IOException { own[4]++; ByteBuffer b = ByteBuffer.allocate(28).order(ByteOrder.LITTLE_ENDIAN); b.putInt(MAGIC); for (int v : own) b.putInt(v); b.putInt(sum(own[0], own[1], own[2], own[3], own[4])); game.seek(0); game.write(b.array()); }
    static void send(String s) throws Exception { byte[] d = (s + "\n").getBytes(StandardCharsets.UTF_8); int o = 0; while (o < d.length) { poll(); int space = GAME - (own[2] - peer[3]); int at = own[2] & GAME - 1; int n = Math.min(d.length - o, Math.min(space, GAME - at)); if (n == 0) { Thread.sleep(5); continue; } game.seek(HEAD + at); game.write(d, o, n); own[2] += n; publish(); o += n; } }
    static void poll() throws IOException { int[] p = read(app); if (p != null) peer = p; }
    static long beatSlot; static StringBuilder in = new StringBuilder();
    static String line(long ms) throws Exception { long t = System.nanoTime() + ms * 1000000; while (System.nanoTime() < t) { int nl = in.indexOf("\n"); if (nl >= 0) { String s = in.substring(0, nl); in.delete(0, nl + 1); return s; } poll(); if (peer[1] != own[0]) return "GONE"; int n = peer[2] - own[3]; if (n > 0) { int at = own[3] & APP - 1; n = Math.min(n, APP - at); byte[] b = new byte[n]; app.seek(HEAD + at); app.readFully(b); own[3] += n; publish(); in.append(new String(b, StandardCharsets.UTF_8)); } else { if (System.nanoTime() / 300000000 != beatSlot) { beatSlot = System.nanoTime() / 300000000; publish(); } Thread.sleep(10); } } return null; }
    public static void main(String[] a) throws Exception {
        app = new RandomAccessFile(a[0] + "/app.link", "r"); game = new RandomAccessFile(a[0] + "/game.link", "rw"); game.setLength(HEAD + GAME);
        int[] first; while ((first = read(app)) == null) Thread.sleep(100);
        own = new int[] {(int) System.nanoTime() | 1, first[0], 0, 0, 0}; publish();
        long t = System.nanoTime(); do { Thread.sleep(20); poll(); } while (peer[1] != own[0] && System.nanoTime() - t < 5e9);
        System.out.println("app answered: " + (peer[1] == own[0]) + " after " + (System.nanoTime() - t) / 1000000 + " ms");
        boolean fallout = a[0].endsWith("FNVDS"); send(fallout ? "HELLO FNVDS/1" : "HELLO SKYRIMDS/1"); if (fallout) { System.out.println("app says: " + line(5000)); send("PONG FNVDS/1"); }
        try (BufferedReader r = new BufferedReader(new FileReader(a[1]))) { String s; int n = 0; while ((s = r.readLine()) != null) if (!s.isEmpty()) { send(s); n++; } System.out.println("sent " + n + " lines"); }
        long until = System.nanoTime() + Long.parseLong(a[2]) * 1000000000L, beat = 0; while (System.nanoTime() < until) { if (System.nanoTime() - beat > 1e9) { if (fallout) send("STATE PLUGINVERSION 1.0.0"); beat = System.nanoTime(); } String s = line(200); if (s != null) { System.out.println("app says: " + s); if (s.equals("GONE")) break; } }
        System.out.println("fake game done");
    }
}
