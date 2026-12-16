package io.github.marfines.study;

import com.google.gson.Gson;
import com.sun.net.httpserver.HttpExchange;
import com.sun.net.httpserver.HttpServer;
import java.io.IOException;
import java.io.StringReader;
import java.net.InetSocketAddress;
import java.nio.charset.StandardCharsets;
import java.util.Map;

final class StudyApi {
    private static final Gson JSON = new Gson();
    private static final int MAX_BYTES = 64 * 1024;

    private StudyApi() { }

    static HttpServer start(InetSocketAddress address) throws IOException {
        HttpServer server = HttpServer.create(address, 32);
        server.createContext("/", StudyApi::handle);
        server.start();
        return server;
    }

    private static void handle(HttpExchange exchange) throws IOException {
        try (exchange) {
            String path = exchange.getRequestURI().getPath();
            String method = exchange.getRequestMethod();
            if (path.equals("/health") && method.equals("GET")) {
                send(exchange, 200, Map.of("status", "ok"));
            } else if (path.equals("/api/summary") && method.equals("POST")) {
                summarize(exchange);
            } else if (path.equals("/health") || path.equals("/api/summary")) {
                exchange.getResponseHeaders().set("Allow", path.equals("/health") ? "GET" : "POST");
                send(exchange, 405, Map.of("error", "Method not allowed"));
            } else {
                send(exchange, 404, Map.of("error", "Not found"));
            }
        }
    }

    private static void summarize(HttpExchange exchange) throws IOException {
        String type = exchange.getRequestHeaders().getFirst("Content-Type");
        if (type == null || !type.split(";", 2)[0].strip().equalsIgnoreCase("application/json")) {
            send(exchange, 415, Map.of("error", "Expected application/json"));
            return;
        }
        byte[] body = exchange.getRequestBody().readNBytes(MAX_BYTES + 1);
        if (body.length > MAX_BYTES) {
            send(exchange, 413, Map.of("error", "Payload too large"));
            return;
        }
        try {
            var input = new StringReader(new String(body, StandardCharsets.UTF_8));
            send(exchange, 200, StudyStats.analyze(input));
        } catch (IllegalArgumentException ex) {
            send(exchange, 400, Map.of("error", ex.getMessage()));
        }
    }

    private static void send(HttpExchange exchange, int status, Object result) throws IOException {
        byte[] body = JSON.toJson(result).getBytes(StandardCharsets.UTF_8);
        exchange.getResponseHeaders().set("Content-Type", "application/json; charset=utf-8");
        exchange.sendResponseHeaders(status, body.length);
        exchange.getResponseBody().write(body);
    }
}
