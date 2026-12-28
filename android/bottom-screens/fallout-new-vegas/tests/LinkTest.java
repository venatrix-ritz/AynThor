package com.fnvds.companion;
import java.io.*; import java.nio.charset.StandardCharsets; import java.security.MessageDigest; import java.util.*;
public class LinkTest {
    static int transfers(FileLink link, int maps, String want, boolean slow) throws Exception {
        BufferedReader in = new BufferedReader(new InputStreamReader(link.input(), StandardCharsets.UTF_8));
        Writer out = new OutputStreamWriter(link.output(), StandardCharsets.UTF_8);
        String hello = in.readLine(); out.write("PING FNVDS/1\n"); out.flush(); String pong = in.readLine();
        System.out.println("handshake " + hello + " / " + pong);
        int good = 0, versions = 0;
        for (int i = 0; i < maps; i++) {
            long t = System.nanoTime(); out.write("GETMAP MOJAVE\n"); out.flush();
            ByteArrayOutputStream body = new ByteArrayOutputStream(); String line; int n = 0;
            while ((line = in.readLine()) != null) {
                if (line.startsWith("STATE PLUGINVERSION")) versions++;
                if (line.startsWith("STATE MAPDATA CHUNK MOJAVE ")) { body.write(Base64.getDecoder().decode(line.substring(27))); if (slow && ++n % 200 == 0) Thread.sleep(60); }
                if (line.startsWith("STATE MAPDATA END")) break;
                if (line.startsWith("STATE MAPDATA ERROR")) { System.out.println(line); break; }
            }
            String got = HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256").digest(body.toByteArray()));
            if (got.equals(want)) good++; else System.out.println("BAD map " + body.size());
            System.out.printf("map %d bytes %d in %d ms%n", i, body.size(), (System.nanoTime() - t) / 1000000);
        }
        // many small commands, none of them valid, must not break the stream
        for (int i = 0; i < 3000; i++) out.write("EQUIP 0 9 filler " + i + "\n"); out.flush();
        out.write("GETMAP NOPE\n"); out.flush(); String line; boolean error = false;
        while ((line = in.readLine()) != null) if (line.contains("ERROR UNKNOWN INVALID_WORLD")) { error = true; break; }
        System.out.println("after 3000 commands the link answers: " + error + ", version lines " + versions);
        return good + (error ? 1 : 0);
    }
    public static void main(String[] a) throws Exception {
        File game = new File(a[0]); String want = a[1]; int ok = 0;
        try (FileLink link = new FileLink(game)) {
            long t = System.nanoTime(); while (!link.accept(3000)) System.out.println("waiting");
            System.out.printf("accepted after %d ms%n", (System.nanoTime() - t) / 1000000);
            ok += transfers(link, 3, want, false); link.drop();
            t = System.nanoTime(); while (!link.accept(3000)) { if (System.nanoTime() - t > 15e9) { System.out.println("no reconnect"); return; } }
            System.out.printf("reconnected after %d ms (same app)%n", (System.nanoTime() - t) / 1000000);
            ok += transfers(link, 1, want, true);
        }
        try (FileLink link = new FileLink(game)) {
            long t = System.nanoTime(); while (!link.accept(3000)) { if (System.nanoTime() - t > 15e9) { System.out.println("no reconnect 2"); return; } }
            System.out.printf("reconnected after %d ms (app restarted)%n", (System.nanoTime() - t) / 1000000);
            ok += transfers(link, 1, want, false);
        }
        System.out.println("PASSED " + ok + " of 8");
        System.exit(0);
    }
}
