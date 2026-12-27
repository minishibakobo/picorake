require "picotest"

class Integer
  def exitstatus
    self
  end
end

root = ARGV[0]
dir = ARGV[1]
unless root && dir
  $stderr.puts "usage: runner.rb <root> <dir> [load_file...]"
  exit 2
end

vm = ENV["PICORUBY"]
if vm.to_s.empty?
  $stderr.puts "PICORUBY is not set"
  exit 2
end

load_files = ARGV[2..-1].to_a.map { |file| File.join(root, file) }
# picotest reads each test file in this process too, to list its tests
load_files.each { |file| load file if file.include?("/test/support/") }
ENV["RUBY"] = vm
filter = ENV["PICOTEST_FILTER"]
filter = nil if filter.to_s.empty?
tmpdir = IO.popen("mktemp -d", "r") { |io| io.read }.to_s.split("\n").first
# one file, so that bin/test can run the files side by side
file = ENV["PICOTEST_FILE"].to_s
entries = file.empty? ? nil : [file]
status = Picotest::Runner.new(File.join(root, dir), filter: filter, entries: entries, load_files: load_files, tmpdir: tmpdir).run
IO.popen("rm -rf '#{tmpdir}'", "r") { |io| io.read }
exit status
