import java.io.BufferedReader
import java.io.InputStreamReader
import java.io.IOException
import java.net.InetSocketAddress
import java.net.ServerSocket
import java.nio.charset.StandardCharsets

fun main(args: Array<String>) {
    ServerSocket().use { server ->
        server.reuseAddress = true
        server.bind(InetSocketAddress("127.0.0.1", 4221))
        while (true) {
            server.accept().use { client ->
                try {
                    val reader = BufferedReader(InputStreamReader(client.getInputStream(), StandardCharsets.UTF_8))
                    val output = client.getOutputStream()
                    while (true) {
                        val request = reader.readLine() ?: break
                        val path = request.split(" ").getOrElse(1) { "/" }
                        val headers = mutableMapOf<String, String>()
                        while (true) {
                            val line = reader.readLine() ?: return@use
                            if (line.isEmpty()) break
                            val colon = line.indexOf(':')
                            if (colon >= 0) headers[line.substring(0, colon).lowercase()] = line.substring(colon + 1).trim()
                        }
                        val body = (if (path.startsWith("/echo/")) path.substring(6) else if (path == "/user-agent") headers["user-agent"] ?: "" else "").toByteArray(StandardCharsets.UTF_8)
                        val status = if (path == "/" || path.startsWith("/echo/") || path == "/user-agent") "200 OK" else "404 Not Found"
                        val encoding = if (false && headers["accept-encoding"] == "gzip") "Content-Encoding: gzip\r\n" else ""
                        val close = headers["connection"].equals("close", ignoreCase = true)
                        val connection = if (close) "Connection: close\r\n" else ""
                        output.write("HTTP/1.1 $status\r\nContent-Type: text/plain\r\nContent-Length: ${body.size}\r\n$encoding$connection\r\n".toByteArray(StandardCharsets.UTF_8))
                        output.write(body); output.flush()
                        if (close) break
                    }
                } catch (error: IOException) { System.err.println(error.message) }
            }
        }
    }
}
