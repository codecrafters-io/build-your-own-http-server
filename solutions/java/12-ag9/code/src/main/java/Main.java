import java.io.*;
import java.net.*;
import java.nio.charset.StandardCharsets;
import java.util.HashMap;

public class Main {
    public static void main(String[] args) throws IOException {
        try (var server = new ServerSocket()) {
            server.setReuseAddress(true);
            server.bind(new InetSocketAddress("127.0.0.1", 4221));
            while (true) {
                try (var client = server.accept()) {
                    var reader = new BufferedReader(new InputStreamReader(client.getInputStream(), StandardCharsets.UTF_8));
                    var output = client.getOutputStream();
                    String first;
                    while ((first = reader.readLine()) != null) {
                        String[] words = first.split(" ");
                        if (words.length < 2) break;
                        String path = words[1], line;
                        var headers = new HashMap<String, String>();
                        while ((line = reader.readLine()) != null && !line.isEmpty()) {
                            int colon = line.indexOf(':');
                            if (colon >= 0) headers.put(line.substring(0, colon).toLowerCase(), line.substring(colon + 1).trim());
                        }
                        if (line == null) break;
                        String content = path.startsWith("/echo/") ? path.substring(6) : path.equals("/user-agent") ? headers.getOrDefault("user-agent", "") : "";
                        byte[] body = content.getBytes(StandardCharsets.UTF_8);
                        String status = path.equals("/") || path.startsWith("/echo/") || path.equals("/user-agent") ? "200 OK" : "404 Not Found";
                        String encoding = false && "gzip".equals(headers.get("accept-encoding")) ? "Content-Encoding: gzip\r\n" : "";
                        boolean close = "close".equalsIgnoreCase(headers.get("connection"));
                        String connection = close ? "Connection: close\r\n" : "";
                        output.write(("HTTP/1.1 " + status + "\r\nContent-Type: text/plain\r\nContent-Length: " + body.length + "\r\n" + encoding + connection + "\r\n").getBytes(StandardCharsets.UTF_8));
                        output.write(body); output.flush();
                        if (close) break;
                    }
                } catch (IOException error) { System.err.println(error.getMessage()); }
            }
        }
    }
}
