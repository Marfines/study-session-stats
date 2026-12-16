package io.github.marfines.study;

import static org.junit.jupiter.api.Assertions.assertEquals;

import com.google.gson.JsonParser;
import com.sun.net.httpserver.HttpServer;
import java.net.InetSocketAddress;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.time.Duration;
import org.junit.jupiter.api.AfterAll;
import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.Test;

class StudyApiTest {
    private static HttpServer server;
    private static final HttpClient CLIENT = HttpClient.newHttpClient();

    @BeforeAll
    static void start() throws Exception {
        server = StudyApi.start(new InetSocketAddress("127.0.0.1", 0));
    }

    @AfterAll
    static void stop() {
        server.stop(0);
    }

    private static HttpResponse<String> request(String path, String contentType, String data)
            throws Exception {
        var address = URI.create("http://127.0.0.1:" + server.getAddress().getPort() + path);
        var request = HttpRequest.newBuilder(address).timeout(Duration.ofSeconds(5));
        if (data != null) {
            request.header("Content-Type", contentType).POST(HttpRequest.BodyPublishers.ofString(data));
        }
        return CLIENT.send(request.build(), HttpResponse.BodyHandlers.ofString());
    }

    @Test
    void calculatesSummaryOverHttp() throws Exception {
        var response = request("/api/summary", "application/json; charset=UTF-8",
                "[{\"subject\":\"Базы данных\",\"minutes\":42}]");
        assertEquals(200, response.statusCode());
        assertEquals("application/json; charset=utf-8", response.headers().firstValue("Content-Type").orElseThrow());
        assertEquals(JsonParser.parseString("""
                {"sessions":1,"totalMinutes":42,"bySubject":{"Базы данных":42}}
                """), JsonParser.parseString(response.body()));
    }

    @Test
    void validatesRequest() throws Exception {
        assertEquals(400, request("/api/summary", "application/json", "{}").statusCode());
        assertEquals(415, request("/api/summary", "text/plain", "[]").statusCode());
        assertEquals(413, request("/api/summary", "application/json", " ".repeat(65537)).statusCode());
    }

    @Test
    void matchesOnlySupportedRoutes() throws Exception {
        assertEquals(200, request("/health", null, null).statusCode());
        assertEquals(404, request("/health/invalid", null, null).statusCode());
        var wrongMethod = request("/api/summary", null, null);
        assertEquals(405, wrongMethod.statusCode());
        assertEquals("POST", wrongMethod.headers().firstValue("Allow").orElseThrow());
    }
}
