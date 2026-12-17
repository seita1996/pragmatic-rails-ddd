# The experiments intentionally contain bad code and are isolated from the
# application check. The selector only accepts a known fixture name.
if ENV["TYPECHECK_PROBE"]
  name = ENV.fetch("TYPECHECK_PROBE")
  raise "unknown fixture" unless /\A[a-z_]+\z/.match?(name) && File.file?("experiments/typecheck/#{name}.rb")
  target :probe do
    signature "sig"
    signature "experiments/sig" if %w[missing_state generic_symbol].include?(name)
    check "experiments/typecheck/#{name}.rb"
    configure_code_diagnostics(Steep::Diagnostic::Ruby.default)
  end
else
  target :domain do
    signature "sig"
    check "app/domain/lending/commands.rb"
    check "app/domain/lending/operations.rb"
    check "app/domain/lending/results.rb"
    check "app/use_cases/lending_workflow.rb"
    check "app/presenters/lending_http_response.rb"
    configure_code_diagnostics(Steep::Diagnostic::Ruby.default)
  end
end
