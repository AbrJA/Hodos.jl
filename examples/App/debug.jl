using Hodos

struct Request
    method::String
    target::String
end

const app_router = @router begin
    GET("/", (req) -> 0)
    GET("/users/{id::Int}", (req, id) -> begin
        println("req = ", req)
        println("id = ", id, " type = ", typeof(id))
        return id
    end)
end

req1 = Request("GET", "/users/42")
res1 = app_router(req1.method, req1.target, req1)
println("RES: ", res1, " TYPE: ", typeof(res1))
