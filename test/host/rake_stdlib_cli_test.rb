class RakeStdlibCliTest < Picotest::Test
  include RakeHelper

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

  def test_env_reaches_the_commands
    results = assert_same_as_rake("env")
    assert_equal([0, 9], [results[0][1], results[0][2].split("\n", -1).size - 1])
  end

  def test_system_spawn_and_popen
    assert_equal(0, assert_same_as_rake("process")[0][1])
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
end
