module Hodos

export @router

@inline function next_segment(path::String, start_idx::Int)
    len = sizeof(path)
    if start_idx > len
        return (SubString(path, 1, 0), start_idx)
    end
    # skip leading slashes
    while start_idx <= len && path[start_idx] == '/'
        start_idx = nextind(path, start_idx)
    end
    if start_idx > len
        return (SubString(path, 1, 0), start_idx)
    end
    end_idx = findnext('/', path, start_idx)
    if end_idx === nothing
        return (view(path, start_idx:len), len + 1)
    else
        return (view(path, start_idx:prevind(path, end_idx)), end_idx)
    end
end

struct RouteSegment
    is_variable::Bool
    value::String      
    type::Union{Type, Symbol}
end

mutable struct RouterNode
    static_children::Dict{String, RouterNode}
    variable_child::Union{Tuple{RouteSegment, RouterNode}, Nothing}
    wildcard_child::Union{Tuple{String, RouterNode}, Nothing}
    handler::Union{Expr, Symbol, Nothing}

    RouterNode() = new(Dict{String, RouterNode}(), nothing, nothing, nothing)
end

function parse_route_template(path::String)
    segments = RouteSegment[]
    parts = split(path, '/', keepempty=false)
    for part in parts
        if startswith(part, "{") && endswith(part, "}")
            inner = part[2:end-1]
            if occursin("::", inner)
                name, typestr = split(inner, "::", limit=2)
                push!(segments, RouteSegment(true, String(name), Symbol(typestr)))
            else
                push!(segments, RouteSegment(true, String(inner), String))
            end
        elseif startswith(part, "*")
            name = part[2:end]
            push!(segments, RouteSegment(true, String(name), Vector{String}))
        else
            push!(segments, RouteSegment(false, String(part), Nothing))
        end
    end
    return segments
end

function build_trie(routes)
    root = RouterNode()
    for (method, path, handler) in routes
        segments = parse_route_template(path)
        # We model the method as the first segment essentially, to share the trie.
        method_seg = RouteSegment(false, method, Nothing)
        segments = [method_seg; segments]
        
        node = root
        for seg in segments
            if seg.is_variable
                if seg.type == Vector{String}
                    if node.wildcard_child === nothing
                        node.wildcard_child = (seg.value, RouterNode())
                    end
                    node = node.wildcard_child[2]
                else
                    if node.variable_child === nothing
                        node.variable_child = (seg, RouterNode())
                    end
                    node = node.variable_child[2]
                end
            else
                if !haskey(node.static_children, seg.value)
                    node.static_children[seg.value] = RouterNode()
                end
                node = node.static_children[seg.value]
            end
        end
        node.handler = handler
    end
    return root
end

function generate_dispatch_node(node::RouterNode, seg_sym::Symbol, idx_sym::Symbol, path_sym::Symbol, req_sym::Symbol, parsed_vars::Vector{Symbol})
    # Base case: if we have a handler, we might be at the end.
    # We must check if `seg_sym == ""` to ensure there are no trailing segments, unless it's a wildcard match.
    
    exprs = []
    
    # 1. Exact match reached
    if node.handler !== nothing
        handler_call = Expr(:call, node.handler, Expr(:..., req_sym), parsed_vars...)
        push!(exprs, quote
            if $(seg_sym) == ""
                return $(handler_call)
            end
        end)
    end
    
    # 2. Static children
    if !isempty(node.static_children)
        static_blocks = []
        for (val, child) in node.static_children
            next_seg = gensym("seg")
            next_idx = gensym("idx")
            child_expr = generate_dispatch_node(child, next_seg, next_idx, path_sym, req_sym, parsed_vars)
            
            push!(static_blocks, quote
                if $(seg_sym) == $val
                    $(next_seg), $(next_idx) = Hodos.next_segment($(path_sym), $(idx_sym))
                    $(child_expr)
                end
            end)
        end
        push!(exprs, Expr(:block, static_blocks...))
    end
    
    # 3. Variable child
    if node.variable_child !== nothing
        seg, child = node.variable_child
        var_sym = gensym(seg.value)
        next_seg = gensym("seg")
        next_idx = gensym("idx")
        
        new_parsed_vars = copy(parsed_vars)
        push!(new_parsed_vars, var_sym)
        
        child_expr = generate_dispatch_node(child, next_seg, next_idx, path_sym, req_sym, new_parsed_vars)
        
        parse_expr = if seg.type == String || seg.type == :String
            quote
                $(var_sym) = String($(seg_sym))
            end
        else
            quote
                $(var_sym) = Base.parse($(seg.type), String($(seg_sym)))
            end
        end
        
        push!(exprs, quote
            if $(seg_sym) != ""
                $(parse_expr)
                $(next_seg), $(next_idx) = Hodos.next_segment($(path_sym), $(idx_sym))
                $(child_expr)
            end
        end)
    end
    
    # 4. Wildcard child
    if node.wildcard_child !== nothing
        val, child = node.wildcard_child
        var_sym = gensym(val)
        new_parsed_vars = copy(parsed_vars)
        push!(new_parsed_vars, var_sym)
        
        # A wildcard consumes the rest of the path
        handler_call = Expr(:call, child.handler, Expr(:..., req_sym), new_parsed_vars...)
        push!(exprs, quote
            if $(seg_sym) != ""
                # reconstruct remaining path from current idx
                # wait, seg_sym is the FIRST part of the wildcard.
                # we need to view from start of seg_sym in path.
                # Actually, seg_sym is a view, and idx_sym is the NEXT index.
                # Let's just take the view from the start of the current segment.
                # But we don't track the start of the current segment directly.
                # It's better to just use `view(path, ...)` but we don't have the exact byte offset easily.
                # We can approximate: if seg_sym != "", it's a SubString.
                $(var_sym) = String(view($(path_sym), $(seg_sym).offset + 1 : sizeof($(path_sym))))
                return $(handler_call)
            end
        end)
    end
    
    return Expr(:block, exprs...)
end

macro router(expr)
    @assert expr.head == :block "Router must be defined in a block"
    
    routes = []
    for line in expr.args
        if line isa Expr && line.head == :call
            method_sym = line.args[1]
            path_str = line.args[2]
            handler = line.args[3]
            method = String(method_sym)
            push!(routes, (method, path_str, handler))
        end
    end
    
    root = build_trie(routes)
    
    path_sym = gensym("path")
    req_sym = gensym("req")
    
    # Initial setup
    method_seg_sym = gensym("method_seg")
    method_idx_sym = gensym("method_idx")
    
    dispatch_body = generate_dispatch_node(root, method_seg_sym, method_idx_sym, path_sym, req_sym, Symbol[])
    
    return quote
        function (method::String, $(path_sym)::String, $(req_sym)...)
            # The root expects `method` to be matched as the first segment
            $(method_seg_sym) = SubString(method, 1, sizeof(method))
            # Start path iteration from 1
            $(method_idx_sym) = 1
            
            $(dispatch_body)
            
            return nothing # or 404 handler
        end
    end
end

end # module
