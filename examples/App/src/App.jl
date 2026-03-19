module App

using Hodos

struct Request
    method::String
    target::String
end

const app_router = @router begin
    GET("/", (req) -> 0)
    GET("/users/{id::Int}", (req, id) -> id)
end

function (@main)(args::Vector{String})::Cint
    req = Request("GET", "/users/42")
    val = app_router(req.method, req.target, req)
    println(Core.stdout, "Router output: ", val, " type: ", typeof(val), " is 42? ", val == 42)
    if val == 42
        return 0
    end
    return 1
end

end
