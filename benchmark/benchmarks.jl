using BenchmarkTools
using Hodos

const router = @router begin
    GET("/", (req) -> "home")
    GET("/api/users", (req) -> "users")
    GET("/api/users/{id::Int}", (req, id) -> "user $id")
    WS("/chat", (req) -> "chat loop")
    GET("/files/*path", (req, static_file) -> "static file")
end

req = missing

println("Benchmarking Hodos.jl router performance...")

# Precompile
router("GET", "/", req)
router("GET", "/api/users", req)
router("GET", "/api/users/123", req)
router("WS", "/chat", req)
router("GET", "/files/doc/testing.md", req)

println("\n1. Root exact match:")
@btime router("GET", "/", req)

println("\n2. Static path exact match:")
@btime router("GET", "/api/users", req)

println("\n3. Path with integer parameter /api/users/{id}:")
@btime router("GET", "/api/users/123", req)

println("\n4. WebSocket pseudo-method match:")
@btime router("WS", "/chat", req)

println("\n5. Catch-all static file match:")
@btime router("GET", "/files/doc/testing.md", req)

println("\n6. Not found fallback:")
@btime router("PUT", "/unknown", req)
