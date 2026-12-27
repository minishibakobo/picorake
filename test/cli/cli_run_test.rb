class CliRunTest < Picotest::Test
  def setup
    @original = Picorake.application
    stamp = "#{Time.now.to_i}_#{Time.now.usec}"
    @path = "/tmp/picorake_cli_run_test_#{stamp}.rb"
    @target = "/tmp/picorake_cli_run_test_#{stamp}.out"
    @source = "/tmp/picorake_cli_run_test_#{stamp}.src"
    $picorake_log = []
  end

  def teardown
    [@path, @target, @source].each { |path| File.unlink(path) if File.exist?(path) }
    ENV.delete("PICORAKE_CLI_RUN_TEST")
    Picorake.application = @original
  end

  def write(path, text)
    File.open(path, "w") { |f| f.puts text }
  end

  def test_second_run_in_the_same_vm_runs_each_action_once
    write(@path, "task :default do\n  $picorake_log << 'run'\nend")
    assert_equal(0, Picorake::CLI.run(["-f", @path]))
    assert_equal(0, Picorake::CLI.run(["-f", @path]))
    assert_equal(["run", "run"], $picorake_log)
  end

  def test_env_assignment_is_removed_after_the_run
    write(@path, "task :default do\n  $picorake_log << ENV['PICORAKE_CLI_RUN_TEST']\nend")
    assert_equal(0, Picorake::CLI.run(["-f", @path, "PICORAKE_CLI_RUN_TEST=x=y"]))
    assert_equal(["x=y"], $picorake_log)
    assert_equal(nil, ENV["PICORAKE_CLI_RUN_TEST"])
  end

  def test_env_assignment_restores_the_previous_value
    ENV["PICORAKE_CLI_RUN_TEST"] = "before"
    write(@path, "task :default do\n  $picorake_log << ENV['PICORAKE_CLI_RUN_TEST']\nend")
    assert_equal(0, Picorake::CLI.run(["-f", @path, "PICORAKE_CLI_RUN_TEST=during"]))
    assert_equal(["during"], $picorake_log)
    assert_equal("before", ENV["PICORAKE_CLI_RUN_TEST"])
  end

  def test_task_arguments_reach_the_action_in_order
    write(@path, "task :push, [:target, :mode] do |t, args|\n  $picorake_log << args[:target] << args[:mode]\nend")
    assert_equal(0, Picorake::CLI.run(["-f", @path, "push[stg,fast]"]))
    assert_equal(["stg", "fast"], $picorake_log)
  end

  def test_several_tasks_run_in_order_and_share_prerequisites
    write(@path, "task(:base) { $picorake_log << 'base' }\ntask(one: :base) { $picorake_log << 'one' }\ntask(two: :base) { $picorake_log << 'two' }")
    assert_equal(0, Picorake::CLI.run(["-f", @path, "one", "two"]))
    assert_equal(["base", "one", "two"], $picorake_log)
  end

  def test_file_task_is_skipped_when_the_target_is_newer
    write(@source, "src")
    write(@path, "file '#{@target}' => '#{@source}' do |t|\n  File.open(t.name, 'w') { |f| f.puts 'out' }\n  $picorake_log << 'built'\nend")
    assert_equal(0, Picorake::CLI.run(["-f", @path, @target]))
    assert_equal(0, Picorake::CLI.run(["-f", @path, @target]))
    assert_equal(["built"], $picorake_log)
  end

  def test_parent_search_loads_rakelib_and_restores_the_directory
    back = Dir.pwd
    root = "/tmp/picorake_cli_run_test_#{Time.now.to_i}_#{Time.now.usec}_dir"
    [root, "#{root}/rakelib", "#{root}/sub"].each { |dir| Dir.mkdir(dir) }
    write("#{root}/Rakefile", "$picorake_log << 'Rakefile'\ntask :default => :two")
    write("#{root}/rakelib/2.rake", "$picorake_log << '2'\ntask :two do\n  $picorake_log << Dir.pwd\nend")
    write("#{root}/rakelib/1.rake", "$picorake_log << '1'")
    Dir.chdir("#{root}/sub")
    from = Dir.pwd
    status = Picorake::CLI.run([])
    after = Dir.pwd
    Dir.chdir("..")
    top = Dir.pwd
    Dir.chdir(back)
    ["Rakefile", "rakelib/1.rake", "rakelib/2.rake"].each { |name| File.unlink("#{root}/#{name}") }
    ["#{root}/sub", "#{root}/rakelib", root].each { |dir| Dir.unlink(dir) }
    assert_equal(0, status)
    assert_equal(["Rakefile", "1", "2", top], $picorake_log)
    assert_equal(from, after)
  end

  def test_absolute_file_option_needs_no_dir_class
    skip("mruby/c cannot remove a constant") if RUBY_ENGINE == "mruby/c"
    write(@path, "task :default do\n  $picorake_log << 'run'\nend")
    dir = Dir
    Object.__send__(:remove_const, :Dir)
    begin
      status = Picorake::CLI.run(["-f", @path])
    ensure
      Object.const_set(:Dir, dir)
    end
    assert_equal(0, status)
    assert_equal(["run"], $picorake_log)
  end

  def test_failing_task_returns_one
    write(@path, "task :default do\n  raise 'boom'\nend")
    assert_equal(1, Picorake::CLI.run(["-f", @path]))
  end

  def test_a_rakefile_that_raises_returns_one_and_runs_nothing
    skip("on mruby/c the process exits with 1 after a Sandbox raised, whatever it did later") if RUBY_ENGINE == "mruby/c"
    write(@path, "task :default do\n  $picorake_log << 'run'\nend\nraise 'boom'")
    assert_equal(1, Picorake::CLI.run(["-f", @path]))
    assert_equal([], $picorake_log)
  end

  def test_a_rakefile_with_a_syntax_error_returns_one
    write(@path, "$picorake_log << 'read'\ntask :default do\n  (")
    assert_equal(1, Picorake::CLI.run(["-f", @path]))
    assert_equal([], $picorake_log)
  end

  def test_no_rakefile_returns_one
    assert_equal(1, Picorake::CLI.run(["-f", @path]))
  end

  def test_unknown_task_returns_one
    write(@path, "task :default")
    assert_equal(1, Picorake::CLI.run(["-f", @path, "nothing"]))
  end

  def test_invalid_option_returns_one
    assert_equal(1, Picorake::CLI.run(["-x"]))
  end
end
