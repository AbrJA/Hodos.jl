module App

using Hodos

# A minimal mock Request
struct Request
    method::String
    target::String
end

const app_router = @router begin
    GET("/", (req) -> "Welcome to Hodos compiled App")
    GET("/users/{id::Int}", (req, id) -> "User ID: $id")
    GET("/hello/{name}", (req, name) -> "Hello, $name!")
end

@main function main(args...)
    try
        # Simulate a root path request
        req1 = Request("GET", "/")
        res1 = app_router(req1.method, req1.target, req1)
        
        # Simulate a path parameter request
        req2 = Request("GET", "/users/42")
        res2 = app_router(req2.method, req2.target, req2)
        
        if res1 == "Welcome to Hodos compiled App" && res2 == "User ID: 42"
            return 0  # Success
        end
        return 1  # Logic error
    catch
        return 2  # Exception
    end
end

end
