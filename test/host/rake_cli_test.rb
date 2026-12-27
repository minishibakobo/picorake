# The Rakefiles in test/rake, run by CRuby's rake and by picorake. Both must print
# the same, exit with the same status and leave the same files.
class RakeCliTest < Picotest::Test
  def setup
    @tmp = "/tmp/picorake_rake_test_#{Time.now.to_i}_#{rand(1_000_000)}"
  end

  def teardown
    Picorake::Spawn.run(["/bin/rm", "-rf", @tmp])
  end

  FILES = "find . | LC_ALL=C sort | while IFS= read -r f; do " \
          "if [ -f \"$f\" ]; then printf '%s %s %s\\n' \"$f\" \"$(ls -ld \"$f\" | cut -c1-10)\" \"$(cksum < \"$f\")\"; else echo \"$f\"; fi; done"

  def outcome(name, command, runs)
    dir = "#{@tmp}/#{command[0].split("/").last}/#{name}"
    Picorake::Spawn.run(["/bin/mkdir", "-p", dir])
    Picorake::Spawn.run(["/bin/cp", "-R", "#{ENV["PICORAKE_TESTS"]}/rake/#{name}/.", dir])
    # picotest sets RUBY to the VM under test, which FileUtils::RUBY would take
    results = runs.map do |args|
      output, status = Picorake::Spawn.run(["env", "-u", "RUBY", *command, *args], chdir: dir, err: :null)
      files, _status = Picorake::Spawn.run(["sh", "-c", FILES], chdir: dir)
      [args, status, output, files]
    end
    results
  end

  def assert_same_as_rake(name, *runs)
    runs = [[]] if runs.empty?
    expected = outcome(name, ["rake"], runs)
    actual = outcome(name, [ENV["PICORAKE"]], runs)
    expected.each_with_index { |result, i| assert_equal(result, actual[i]) }
    expected
  end

  def test_fileutils
    assert_equal(0, assert_same_as_rake("fileutils")[0][1])
  end

  def test_shellwords
    assert_equal(0, assert_same_as_rake("shellwords")[0][1])
  end

  def test_open3
    assert_equal(0, assert_same_as_rake("open3")[0][1])
  end

  def test_tmpdir
    assert_equal(0, assert_same_as_rake("tmpdir")[0][1])
  end

  def test_timeout
    assert_equal(0, assert_same_as_rake("timeout")[0][1])
  end

  def test_system_spawn_and_popen
    assert_equal(0, assert_same_as_rake("process")[0][1])
  end

  def test_task_api_and_directory
    results = assert_same_as_rake("tasks", [], ["args"], ["undefined"])
    assert_equal([0, 0, 1], results.map { |result| result[1] })
  end

  def test_exit_and_abort
    results = assert_same_as_rake("exits", ["exit3"], ["exit0"], ["exit_false"], ["abort"], ["raise"], ["next"], ["at_exit"])
    assert_equal([3, 0, 1, 1, 1, 0, 1], results.map { |result| result[1] })
  end

  def test_clean_and_clobber
    results = assert_same_as_rake("clean", [], ["clean"], ["clobber"], ["clobber"])
    assert_equal([0, 0, 0, 0], results.map { |result| result[1] })
  end

  def test_test_task
    results = assert_same_as_rake("testtask", [], ["verbose"], ["failing"], ["test", "TEST=test/sub/two_test.rb"], ["test", "TESTOPTS=-x --name=a"])
    assert_equal([0, 0, 1, 0, 0], results.map { |result| result[1] })
  end

  # the rest of the output names the directory it ran in
  def test_picotest_runner
    results = [["rake"], [ENV["PICORAKE"]]].map do |command|
      outcome("picotest", command, [[], ["FAILS=1"]]).map do |args, status, output, _files|
        [args, status, output.split("\n").select { |line| line.include?("Total:") || line.include?("Expected") }]
      end
    end
    assert_equal(results[0], results[1])
    assert_equal([0, 1], results[1].map { |result| result[1] })
  end

  def test_sh_with_an_environment_and_the_ruby_it_starts
    results = assert_same_as_rake("sh", [], ["fails"])
    assert_equal([0, 1], results.map { |result| result[1] })
  end

  def test_messages_of_abort_and_sh_go_to_stderr
    dir = "#{ENV["PICORAKE_TESTS"]}/rake"
    output, status = Picorake::Spawn.run([ENV["PICORAKE"], "abort"], chdir: "#{dir}/exits")
    assert_equal(["the message\n", 1], [output, status])
    output, _status = Picorake::Spawn.run([ENV["PICORAKE"], "fails"], chdir: "#{dir}/sh")
    assert_equal("A=1 sh -c exit 5\npicorake aborted!\nCommand failed with status (5): A=1 sh -c exit 5\n", output)
  end
end
