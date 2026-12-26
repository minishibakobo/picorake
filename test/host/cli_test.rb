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

  def test_runs_default_task_from_rakefile_in_cwd
    write("Rakefile", <<'RAKEFILE')
task :default do
  puts "default ran"
end
RAKEFILE
    output, status = run_cli
    assert_equal(0, status)
    assert_equal("default ran\n", output)
  end

  def test_file_option_selects_the_rakefile
    write("Other.rb", <<'RAKEFILE')
task :hello do
  puts "from other"
end
RAKEFILE
    output, status = run_cli("-f", "Other.rb", "hello")
    assert_equal(0, status)
    assert_equal("from other\n", output)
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

  def test_task_arguments_are_mapped_in_order
    write("Rakefile", <<'RAKEFILE')
task :greet, [:first, :second] do |t, args|
  puts "#{args[:first]}-#{args[:second]}"
end
RAKEFILE
    output, status = run_cli("greet[a,b]")
    assert_equal(0, status)
    assert_equal("a-b\n", output)
  end

  def test_several_tasks_run_in_order_and_share_prerequisites
    write("Rakefile", <<'RAKEFILE')
task :base do
  puts "base"
end
task one: :base do
  puts "one"
end
task two: :base do
  puts "two"
end
RAKEFILE
    output, status = run_cli("one", "two")
    assert_equal(0, status)
    assert_equal("base\none\ntwo\n", output)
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

  def test_name_value_sets_env
    write("Rakefile", <<'RAKEFILE')
task :show do
  puts "value=#{ENV['PICORAKE_CLI_TEST']}"
end
RAKEFILE
    output, status = run_cli("PICORAKE_CLI_TEST=x=y", "show")
    assert_equal(0, status)
    assert_equal("value=x=y\n", output)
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

  def test_unknown_task_fails
    write("Rakefile", "task :real do\nend")
    output, status = run_cli("nope")
    assert_equal(1, status)
    assert_true(output.include?("picorake aborted!"))
    assert_true(output.include?("nope"))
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

  def test_file_task_is_built_when_target_is_missing
    write("Rakefile", FILE_RAKEFILE)
    write("src.txt", "s")
    output, status = run_cli("out.txt")
    assert_equal(0, status)
    assert_equal("building out.txt\n", output)
  end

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
