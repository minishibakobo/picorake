class CliTest < Picotest::Test
  def setup
    @picorake = ENV["PICORAKE"]
    @dir = "/tmp/picorake_cli_test_#{Time.now.to_i}_#{rand(1_000_000)}"
    Picorake::Spawn.run(["/bin/mkdir", "-p", @dir])
  end

  def teardown
    Picorake::Spawn.run(["/bin/rm", "-rf", @dir])
  end

  def write(name, text)
    File.open("#{@dir}/#{name}", "w") { |f| f.puts text }
  end

  def run_cli(*args, from: @dir)
    Picorake::Spawn.run([@picorake, *args], chdir: from)
  end

  def mkdir(name)
    Picorake::Spawn.run(["/bin/mkdir", "-p", "#{@dir}/#{name}"])
    "#{@dir}/#{name}"
  end

  def real_dir
    Picorake::Spawn.run(["/bin/pwd", "-P"], chdir: @dir)[0].strip
  end

  def test_searches_parent_directories_and_runs_there
    write("Rakefile", "task :default do\n  sh \"/bin/pwd\", \"-P\"\nend")
    output, status = run_cli(from: mkdir("a/b"))
    assert_equal(0, status)
    assert_equal("(in #{real_dir})\n/bin/pwd -P\n#{real_dir}\n", output)
  end

  def test_nearest_rakefile_wins
    write("Rakefile", "task(:default) { puts 'outer' }")
    sub = mkdir("a")
    write("a/Rakefile", "task(:default) { puts 'inner' }")
    assert_equal(["inner\n", 0], run_cli(from: sub))
  end

  def test_other_rakefile_names
    write("Rakefile.rb", "task(:default) { puts 'rb' }")
    assert_equal(["rb\n", 0], run_cli)
  end

  def test_file_option_searches_parent_directories
    write("Other.rb", "task(:default) { puts 'other' }")
    output, status = run_cli("-f", "Other.rb", from: mkdir("a"))
    assert_equal(0, status)
    assert_equal("(in #{real_dir})\nother\n", output)
  end

  def test_loads_rakelib_in_name_order_after_the_rakefile
    write("Rakefile", "$order = ['Rakefile']\ntask default: 'lib:show'")
    mkdir("rakelib")
    write("rakelib/b.rake", "$order << 'b'")
    write("rakelib/a.rake", "$order << 'a'\nnamespace :lib do\n  desc 'Show'\n  task(:show) { puts $order.join(',') }\nend")
    write("rakelib/helper.rb", "$order << 'helper'")
    assert_equal(["Rakefile,a,b\n", 0], run_cli)
    assert_equal(["picorake lib:show  # Show\n", 0], run_cli("-T"))
    output, _status = run_cli(from: mkdir("sub"))
    assert_equal("(in #{real_dir})\nRakefile,a,b\n", output)
  end

  def touch(name, stamp)
    Picorake::Spawn.run(["/usr/bin/touch", "-t", stamp, "#{@dir}/#{name}"])
  end

  # out is made of 600 files, all of one second, and only the last is newer than out
  def many_files_of_one_second
    names = (1..600).map { |i| "src #{i}" }
    [["1", names], ["5", ["out"]], ["9", ["src 600"]]].each do |fraction, files|
      Picorake::Spawn.run(["/usr/bin/touch", "-d", "2023-11-14T22:13:20.#{fraction}", *files], chdir: @dir)
    end
    write("Rakefile", "file('out' => (1..600).map { |i| \"src \#{i}\" }) { puts 'built' }\nfile('old' => 'src 1') { puts 'built old' }")
  end

  # runs with this script as the stat command, which adds a line to the file log
  def run_with_stat(script, *args)
    mkdir("bin")
    write("bin/stat", "#!/bin/sh\necho x >> \"#{@dir}/log\"\n#{script}")
    Picorake::Spawn.run(["/bin/chmod", "+x", "#{@dir}/bin/stat"])
    result = Picorake::Spawn.run(["env", "PATH=#{@dir}/bin:#{ENV["PATH"]}", @picorake, *args], chdir: @dir)
    calls = File.exist?("#{@dir}/log") ? File.read("#{@dir}/log").split("\n").size : 0
    [*result, calls]
  end

  def test_stat_runs_only_for_files_of_the_same_second
    many_files_of_one_second
    output, status, calls = run_with_stat("exec /usr/bin/stat \"$@\"", "out")
    assert_equal(["built\n", 0], [output, status])
    # one for each 500 files, and one more where the first form of the options is refused
    assert_equal(true, calls == 2 || calls == 3)
    Picorake::Spawn.run(["/bin/rm", "#{@dir}/log"])
    touch("old", "202311150000")
    assert_equal(["", 0, 0], run_with_stat("exec /usr/bin/stat \"$@\"", "old"))
  end

  def test_files_of_the_same_second_are_equal_without_a_stat_that_knows_more
    many_files_of_one_second
    assert_equal(["", 0], run_with_stat("echo broken >&2; exit 1", "out")[0, 2])
    assert_equal(["", 0], run_with_stat("echo 1700000000", "out")[0, 2])
  end

  def test_version_prints_the_picorake_and_picoruby_commits
    version, _status = Picorake::Spawn.run([ENV["PICORAKE_VM"], "--version"])
    picoruby = version[/ ([0-9a-f]+)\)/, 1]
    output, status = run_cli("-V")
    lines = output.split("\n")
    assert_equal(0, status)
    assert_equal(2, lines.size)
    assert_true(lines[0].start_with?("picorake "))
    assert_false(lines[0] == "picorake unknown")
    assert_equal("picoruby #{picoruby}", lines[1])
  end

  def test_missing_rakefile_fails
    output, status = run_cli
    assert_equal(1, status)
    assert_true(output.include?("picorake aborted!"))
    assert_true(output.include?("No Rakefile found (looking for: rakefile, Rakefile, rakefile.rb, Rakefile.rb)"))
  end

  def test_list_prints_described_tasks_only
    write("Rakefile", <<'RAKEFILE')
desc "Build it"
task :build, [:item] do
end

desc "Run tests"
task :test do
end

task :hidden do
end
RAKEFILE
    output, status = run_cli("-T")
    assert_equal(0, status)
    assert_equal("picorake build[item]  # Build it\npicorake test         # Run tests\n", output)
  end

  def test_dry_run_prints_the_plan_without_running
    write("Rakefile", <<'RAKEFILE')
task :a do
  puts "ran a"
end
task b: :a do
  puts "ran b"
end
RAKEFILE
    output, status = run_cli("-n", "b")
    assert_equal(0, status)
    assert_equal("** Execute (dry run) a\n** Execute (dry run) b\n", output)
  end

  def test_a_long_name_reaches_the_commands
    write("Rakefile", "task :default do\n  sh \"/usr/bin/printenv\", \"PICORAKE_NAME_LONGER_THAN_27_BYTES\"\nend")
    output, status = run_cli("PICORAKE_NAME_LONGER_THAN_27_BYTES=value")
    assert_equal(["/usr/bin/printenv PICORAKE_NAME_LONGER_THAN_27_BYTES\nvalue\n", 0], [output, status])
  end

  def test_failing_task_aborts_with_status_1
    write("Rakefile", <<'RAKEFILE')
task :boom do
  raise "exploded"
end
RAKEFILE
    output, status = run_cli("boom")
    assert_equal(1, status)
    assert_equal("picorake aborted!\nexploded\n", output)
  end

  def test_sh_runs_argv_and_streams_output
    write("Rakefile", <<'RAKEFILE')
task :go do
  puts "before"
  sh "/bin/echo", "hello", "a b"
  puts "after"
end
RAKEFILE
    output, status = run_cli("go")
    assert_equal(0, status)
    assert_equal("before\n/bin/echo hello a b\nhello a b\nafter\n", output)
  end

  def test_sh_passes_special_characters_verbatim
    write("Rakefile", <<'RAKEFILE')
task :go do
  sh "/bin/echo", "$HOME", "a;b", "*"
end
RAKEFILE
    output, status = run_cli("go")
    assert_equal(0, status)
    assert_true(output.include?("\n$HOME a;b *\n"))
  end

  def test_sh_failure_raises_with_status
    write("Rakefile", <<'RAKEFILE')
task :go do
  sh "/bin/sh", "-c", "exit 3"
  puts "not reached"
end
RAKEFILE
    output, status = run_cli("go")
    assert_equal(1, status)
    assert_true(output.include?("Command failed with status (3): /bin/sh -c exit 3"))
    assert_false(output.include?("not reached"))
  end

  def test_sh_refuses_shell_strings
    write("Rakefile", <<'RAKEFILE')
task :go do
  sh "echo hi"
end
RAKEFILE
    output, status = run_cli("go")
    assert_equal(1, status)
    assert_true(output.include?("sh does not run shell strings"))
    assert_false(output.include?("hi\n"))
  end

  def test_sh_chdir
    write("Rakefile", <<'RAKEFILE')
task :go do
  sh "/bin/pwd", chdir: "/"
end
RAKEFILE
    output, status = run_cli("go")
    assert_equal(0, status)
    assert_true(output.end_with?("\n/\n"))
  end

  def test_sh_gives_the_child_an_empty_stdin
    write("Rakefile", <<'RAKEFILE')
task :go do
  sh "/bin/sh", "-c", "read line; echo got=$line"
end
RAKEFILE
    output, _status = Picorake::Spawn.run([@picorake, "go"], chdir: @dir, stdin: "typed\n")
    assert_true(output.end_with?("\ngot=\n"))
  end

  def test_sh_does_not_hand_a_single_argument_to_a_shell
    write("Rakefile", <<'RAKEFILE')
task :go do
  sh "true;pwd"
end
RAKEFILE
    output, status = run_cli("go")
    assert_equal(1, status)
    assert_false(output.include?(@dir))
  end

  def test_sh_reports_a_command_that_cannot_be_started
    write("Rakefile", <<'RAKEFILE')
task :go do
  sh "nosuchcommand", "x"
end
RAKEFILE
    output, status = run_cli("go")
    assert_equal(1, status)
    assert_true(output.include?("picorake aborted!\n"))
    assert_true(output.split("picorake aborted!\n")[1].include?("nosuchcommand"))
  end

  def test_sh_chdir_to_a_missing_directory_fails
    write("Rakefile", <<'RAKEFILE')
task :go do
  sh "/bin/echo", "ran", chdir: "/nosuch"
end
RAKEFILE
    output, status = run_cli("go")
    assert_equal(1, status)
    assert_false(output.include?("\nran\n"))
  end

  def test_sh_signal_death_is_128_plus_signal
    write("Rakefile", <<'RAKEFILE')
task :go do
  sh "/bin/sh", "-c", "kill -9 $$"
end
RAKEFILE
    output, status = run_cli("go")
    assert_equal(1, status)
    assert_true(output.include?("Command failed with status (137)"))
  end

  # picorake-spawn stops the command; a VM without it refuses to start one it could not stop
  def test_sh_timeout_never_lets_the_command_finish
    write("Rakefile", <<'RAKEFILE')
task :go do
  sh "/bin/sh", "-c", "sleep 2; echo finished", timeout_ms: 100
end
RAKEFILE
    output, status = run_cli("go")
    assert_equal(1, status)
    assert_false(output.include?("\nfinished\n"))
    assert_true(output.include?("timeout_ms") || output.include?("timed out") || output.include?("timeout"))
  end

  FILE_RAKEFILE = <<'RAKEFILE'
file "src.txt"

file "out.txt" => "src.txt" do |t|
  puts "building #{t.name}"
end
RAKEFILE

  def test_file_task_is_skipped_when_target_is_newer
    write("Rakefile", FILE_RAKEFILE)
    write("src.txt", "s")
    write("out.txt", "o")
    touch("src.txt", "202001010000")
    touch("out.txt", "202001020000")
    output, status = run_cli("out.txt")
    assert_equal(0, status)
    assert_equal("", output)
  end

  def test_file_task_is_rebuilt_when_source_is_newer
    write("Rakefile", FILE_RAKEFILE)
    write("src.txt", "s")
    write("out.txt", "o")
    touch("out.txt", "202001010000")
    touch("src.txt", "202001020000")
    output, status = run_cli("out.txt")
    assert_equal(0, status)
    assert_equal("building out.txt\n", output)
  end
end
