using Hodos

const router = @router begin
    GET("/", (req) -> "home")
    GET("/users/{id::Int}", (req, id) -> "user $id")
    WS("/chat", (req) -> "chat room")
end

req = missing
# Force compilation
router("GET", "/users/10", req)

# Print typed AST to verify no dynamic dispatch
import InteractiveUtils
InteractiveUtils.code_typed(router, (String, String, Missing)) |> show
println("\n\nType stability check complete")
