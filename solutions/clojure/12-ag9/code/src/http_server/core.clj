(ns http-server.core
  (:gen-class)
  (:require [clojure.string :as str])
  (:import [java.net ServerSocket InetSocketAddress]
           [java.io BufferedReader InputStreamReader]
           [java.nio.charset StandardCharsets]))

(defn serve [client]
  (with-open [client client]
    (let [input (BufferedReader. (InputStreamReader. (.getInputStream client) StandardCharsets/UTF_8))
          output (.getOutputStream client)]
      (loop []
        (when-let [request (.readLine input)]
          (let [path (second (str/split request #" "))
                headers (loop [fields {}]
                          (let [line (.readLine input)]
                            (if (or (nil? line) (= line "")) fields
                              (let [[key value] (str/split line #":" 2)]
                                (recur (assoc fields (str/lower-case key) (str/trim (or value ""))))))))
                [status body] (cond (str/starts-with? path "/echo/") ["200 OK" (subs path 6)]
                                   (= path "/user-agent") ["200 OK" (get headers "user-agent" "")]
                                   (= path "/") ["200 OK" ""]
                                   :else ["404 Not Found" ""])
                data (.getBytes body StandardCharsets/UTF_8)
                close (= "close" (str/lower-case (get headers "connection" "")))
                encoding (if (and false (= "gzip" (get headers "accept-encoding"))) "Content-Encoding: gzip\r\n" "")
                head (str "HTTP/1.1 " status "\r\nContent-Type: text/plain\r\nContent-Length: " (alength data) "\r\n" encoding (if close "Connection: close\r\n" "") "\r\n")]
            (.write output (.getBytes head StandardCharsets/UTF_8))
            (.write output data)
            (.flush output)
            (when-not close (recur))))))))

(defn -main [& _]
  (with-open [server (ServerSocket.)]
    (.setReuseAddress server true)
    (.bind server (InetSocketAddress. "127.0.0.1" 4221))
    (while true
      (try (serve (.accept server))
           (catch java.io.IOException error (binding [*out* *err*] (println (.getMessage error))))))))
