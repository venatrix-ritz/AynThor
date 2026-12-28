package kathaus.skyrimds;

import com.sun.net.httpserver.HttpServer;
import java.io.File;
import java.io.OutputStream;
import java.net.InetSocketAddress;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.util.concurrent.Executors;
import java.util.concurrent.LinkedBlockingQueue;

/** PC stand-in for MainActivity: the real LineLink and FileLink, with the page served over HTTP. */
public final class PcHost {
    public static void main(String[] arguments) throws Exception {
        File game = new File(arguments[0]), page = new File(arguments[1]);
        LinkedBlockingQueue<String> events = new LinkedBlockingQueue<>();
        long[] seen = new long[2];
        LineLink link = new LineLink(() -> game, new LineLink.Listener() {
            public void connected(boolean now) {
                System.out.println("LINK " + now);
                events.add("status " + (now ? "connected" : "waiting"));
            }
            public void line(String line) {
                seen[0]++;
                seen[1] += line.length();
                events.add("line " + line);
            }
        });
        HttpServer server = HttpServer.create(new InetSocketAddress("127.0.0.1", Integer.parseInt(arguments[2])), 0);
        server.setExecutor(Executors.newCachedThreadPool());
        server.createContext("/events", exchange -> {
            exchange.getResponseHeaders().set("Content-Type", "text/event-stream");
            exchange.sendResponseHeaders(200, 0);
            try (OutputStream out = exchange.getResponseBody()) {
                for (;;) {
                    out.write(("data: " + events.take() + "\n\n").getBytes(StandardCharsets.UTF_8));
                    out.flush();
                }
            } catch (InterruptedException stopped) {
                Thread.currentThread().interrupt();
            }
        });
        server.createContext("/send", exchange -> {
            String line = new String(exchange.getRequestBody().readAllBytes(), StandardCharsets.UTF_8);
            byte[] reply = String.valueOf(link.send(line)).getBytes(StandardCharsets.UTF_8);
            exchange.sendResponseHeaders(200, reply.length);
            exchange.getResponseBody().write(reply);
            exchange.close();
        });
        server.createContext("/seen", exchange -> {
            byte[] reply = (seen[0] + " lines " + seen[1] + " bytes").getBytes(StandardCharsets.UTF_8);
            exchange.sendResponseHeaders(200, reply.length);
            exchange.getResponseBody().write(reply);
            exchange.close();
        });
        server.createContext("/", exchange -> {
            File file = new File(page, exchange.getRequestURI().getPath());
            byte[] data = file.isFile() ? Files.readAllBytes(file.toPath()) : new byte[0];
            String name = file.getName();
            exchange.getResponseHeaders().set("Content-Type", name.endsWith(".html") ? "text/html" : name.endsWith(".js") ? "text/javascript"
                    : name.endsWith(".css") ? "text/css" : name.endsWith(".svg") ? "image/svg+xml" : "application/octet-stream");
            exchange.sendResponseHeaders(file.isFile() ? 200 : 404, data.length == 0 ? -1 : data.length);
            exchange.getResponseBody().write(data);
            exchange.close();
        });
        server.start();
        System.out.println("READY");
    }
}
