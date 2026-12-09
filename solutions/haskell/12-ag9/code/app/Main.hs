{-# LANGUAGE OverloadedStrings #-}
module Main where

import Control.Exception (IOException, bracket, catch)
import Control.Monad (forever, unless, when)
import qualified Data.ByteString.Char8 as B
import Data.Char (isSpace, toLower)
import Data.Maybe (fromMaybe)
import Network.Socket
import System.IO
import Text.Read (readMaybe)

headers :: Handle -> IO [(String, String)]
headers client = do
    line <- B.unpack <$> B.hGetLine client
    if line == "\r" || null line then pure [] else do
        let (key, rest) = break (== ':') line
        let value = reverse (dropWhile isSpace (reverse (dropWhile isSpace (drop 1 rest))))
        ((map toLower key, value) :) <$> headers client

serve :: Handle -> IO ()
serve client = do
    eof <- hIsEOF client
    unless eof $ do
        first <- words <$> hGetLine client
        let path = if length first >= 2 then first !! 1 else "/"
        fields <- headers client
        let field key = fromMaybe "" (lookup key fields)
        let size = fromMaybe 0 (readMaybe (field "content-length") :: Maybe Int)
        when (size > 0) (B.hGet client size >> pure ())
        let (status, content) = if take 6 path == "/echo/" then ("200 OK", drop 6 path)
                               else if path == "/user-agent" then ("200 OK", field "user-agent")
                               else if path == "/" then ("200 OK", "") else ("404 Not Found", "")
        let body = B.pack content
        let encoding = if False && field "accept-encoding" == "gzip" then "Content-Encoding: gzip\r\n" else ""
        let closing = map toLower (field "connection") == "close"
        B.hPut client (B.pack ("HTTP/1.1 " ++ status ++ "\r\nContent-Type: text/plain\r\nContent-Length: " ++ show (B.length body) ++ "\r\n" ++ encoding ++ (if closing then "Connection: close\r\n" else "") ++ "\r\n"))
        B.hPut client body
        hFlush client
        unless closing (serve client)

main :: IO ()
main = withSocketsDo $ do
    server <- socket AF_INET Stream defaultProtocol
    setSocketOption server ReuseAddr 1
    bind server (SockAddrInet 4221 (tupleToHostAddress (127,0,0,1)))
    listen server 16
    forever $ bracket (accept server >>= \(client, _) -> socketToHandle client ReadWriteMode) hClose $ \client ->
        (hSetBuffering client NoBuffering >> serve client) `catch` (\error -> hPrint stderr (error :: IOException))
