using Test
using Hodos

const my_router = @router begin
    GET("/", (req) -> "root")
    GET("/users", (req) -> "users")
    GET("/users/{id::Int}", (req, id) -> "user $id")
    POST("/users/{name}", (req, name) -> "created $name")
    GET("/files/*path", (req, path) -> "file $path")
    WS("/chat", (req) -> "chat session")
end

@testset "Hodos.jl Router" begin
    @test my_router("GET", "/", missing) == "root"
    @test my_router("GET", "/users", missing) == "users"
    @test my_router("GET", "/users/123", missing) == "user 123"
    @test my_router("POST", "/users/alice", missing) == "created alice"
    @test my_router("GET", "/files/doc/readme.md", missing) == "file doc/readme.md"
    @test my_router("WS", "/chat", missing) == "chat session"
    @test my_router("PUT", "/unknown", missing) === nothing

    # Type stability checks using @inferred
    @test (@inferred Union{Nothing, String} my_router("GET", "/users/123", missing)) == "user 123"
    @test (@inferred Union{Nothing, String} my_router("PUT", "/unknown", missing)) === nothing
end
