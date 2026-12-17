require "ripper"

# A deliberately narrow syntactic must-use convention, NOT a type checker.
# Flag known Result-returning calls in a non-tail statement position.
module ResultDiscardLint
  PRODUCERS = {
    "Lending::Results" => %w[success failure],
    "Lending::Operations" => %w[decide checkout extend_loan reserve],
    "LendingWorkflow" => %w[validate]
  }.freeze
  CHAINS = %w[bind fmap alt_map or or_fmap tee].freeze
  # Slots containing expression sequences (not argument lists).
  BODIES = {
    program: [1], bodystmt: [1], if: [2], unless: [2], elsif: [2],
    else: [1], when: [2], in: [2], rescue: [3], ensure: [1],
    brace_block: [2], while: [2], until: [2], for: [3]
  }.freeze

  def self.inspect_source(source)
    tree = Ripper.sexp(source)
    raise SyntaxError, "unable to parse Ruby source" unless tree

    violations = []
    visit(tree, violations)
    violations.sort
  end

  def self.visit(node, violations)
    return unless node.is_a?(Array)

    BODIES.fetch(node.first, []).each do |index|
      statements = node[index]
      next unless statements.is_a?(Array)

      statements.reject { |s| s == [:void_stmt] }[0...-1].each do |statement|
        token = result_call(statement)
        violations << token[2] if token
      end
    end
    node.each { |child| visit(child, violations) if child.is_a?(Array) }
  end

  def self.result_call(node)
    return unless node.is_a?(Array)

    case node[0]
    when :method_add_arg, :method_add_block
      result_call(node[1])
    when :call, :command_call
      receiver, method = node[1], node[3]
      return unless method.is_a?(Array)
      name = method[1]
      if PRODUCERS.fetch(constant_path(receiver), []).include?(name)
        method
      elsif CHAINS.include?(name)
        result_call(receiver)
      end
    end
  end

  def self.constant_path(node)
    return unless node.is_a?(Array)

    case node[0]
    when :var_ref, :const_ref, :top_const_ref
      node[1][1] if node[1][0] == :@const
    when :const_path_ref
      parent = constant_path(node[1])
      "#{parent}::#{node[2][1]}" if parent
    end
  end
end

if $PROGRAM_NAME == __FILE__
  paths = ARGV.flat_map { |path| File.directory?(path) ? Dir[File.join(path, "**/*.rb")] : [path] }
  abort "Usage: ruby script/result_discard_lint.rb PATH..." if paths.empty?
  failures = 0
  paths.uniq.sort.each do |path|
    begin
      ResultDiscardLint.inspect_source(File.read(path)).each do |line, column|
        warn "#{path}:#{line}:#{column + 1}: discarded Result from a known producer"
        failures += 1
      end
    rescue SyntaxError => error
      warn "#{path}: #{error.message}"
      failures += 1
    end
  end
  puts "ResultDiscardLint: #{failures} violation(s) in #{paths.uniq.length} file(s)"
  exit(failures.zero? ? 0 : 1)
end
