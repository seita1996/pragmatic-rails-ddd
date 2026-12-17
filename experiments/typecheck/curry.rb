# @type var operation: ^(Integer, String) -> String
operation = ->(count, name) { name * count }
partial = operation.curry.call(2)
partial.call(14) # This is deliberately the wrong type.
