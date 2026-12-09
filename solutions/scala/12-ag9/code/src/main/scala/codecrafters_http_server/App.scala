package codecrafters_http_server

import java.io.{BufferedReader, InputStreamReader, IOException}
import java.net.{InetSocketAddress, ServerSocket}
import java.nio.charset.StandardCharsets
import scala.collection.mutable

object Main {
  def main(args: Array[String]): Unit = {
    val server = new ServerSocket()
    server.setReuseAddress(true)
    server.bind(new InetSocketAddress("127.0.0.1", 4221))
    while (true) {
      val client = server.accept()
      try {
        val reader = new BufferedReader(new InputStreamReader(client.getInputStream, StandardCharsets.UTF_8))
        val output = client.getOutputStream
        var request = reader.readLine()
        while (request != null) {
          val path = request.split(" ").lift(1).getOrElse("/")
          val headers = mutable.Map.empty[String, String]
          var line = reader.readLine()
          while (line != null && line.nonEmpty) {
            val colon = line.indexOf(':')
            if (colon >= 0) headers(line.substring(0, colon).toLowerCase) = line.substring(colon + 1).trim
            line = reader.readLine()
          }
          if (line == null) request = null
          else {
            val content = if (path.startsWith("/echo/")) path.substring(6) else if (path == "/user-agent") headers.getOrElse("user-agent", "") else ""
            val body = content.getBytes(StandardCharsets.UTF_8)
            val status = if (path == "/" || path.startsWith("/echo/") || path == "/user-agent") "200 OK" else "404 Not Found"
            val encoding = if (false && headers.get("accept-encoding").contains("gzip")) "Content-Encoding: gzip\r\n" else ""
            val close = headers.getOrElse("connection", "").equalsIgnoreCase("close")
            val connection = if (close) "Connection: close\r\n" else ""
            output.write(s"HTTP/1.1 $status\r\nContent-Type: text/plain\r\nContent-Length: ${body.length}\r\n$encoding$connection\r\n".getBytes(StandardCharsets.UTF_8))
            output.write(body); output.flush()
            request = if (close) null else reader.readLine()
          }
        }
      } catch { case error: IOException => System.err.println(error.getMessage) }
      finally client.close()
    }
  }
}
