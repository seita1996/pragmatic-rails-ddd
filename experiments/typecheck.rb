require "open3"
require "json"

Dir.chdir(File.expand_path("..", __dir__))
probes = %w[valid_transition invalid_transition unchecked_transition curry explicit_factory ignored_result missing_state generic_symbol invalid_command raw_command valid_command]
report = {}
probes.each do |name|
  output, status = Open3.capture2e({ "TYPECHECK_PROBE" => name }, "bundle", "exec", "steep", "check", "--jobs", "1")
  # A crash or signature/configuration problem is NOT evidence of a detection.
  detected = output.lines.any? { |line| line.include?("experiments/typecheck/#{name}.rb:") && line.include?("[error]") }
  classification = if status.success? then "accepted"
  elsif detected then "rejected"
  else "inconclusive"
  end
  report[name] = { classification: classification, exit_code: status.exitstatus, diagnostics: output }
  warn "#{name}: #{classification}"
end
puts JSON.pretty_generate(report)
abort "Type checker controls failed; results are inconclusive" unless report["valid_transition"][:classification] == "accepted" &&
  report["invalid_transition"][:classification] == "rejected" &&
  report["explicit_factory"][:classification] == "rejected" &&
  report["valid_command"][:classification] == "accepted" &&
  report["invalid_command"][:classification] == "rejected" &&
  report["raw_command"][:classification] == "rejected"
abort "At least one probe is inconclusive" if report.values.any? { |value| value[:classification] == "inconclusive" }
