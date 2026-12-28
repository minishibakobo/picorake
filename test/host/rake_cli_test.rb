class RakeCliTest < Picotest::Test
  include RakeHelper

  def test_task_api_and_directory
    results = assert_same_as_rake("tasks", [], ["args"], ["undefined"])
    assert_equal([0, 0, 1], results.map { |result| result[1] })
  end

  def test_files_of_the_same_second
    results = assert_same_as_rake("times", [], ["built"])
    assert_equal("newer\n-newer \\ name\nnewer than a link\nof this second\ndone\n", results[0][2])
    assert_equal("built\n", results[1][2])
  end

  def test_exit_and_abort
    results = assert_same_as_rake("exits", ["exit3"], ["exit0"], ["exit_false"], ["abort"], ["raise"], ["next"], ["at_exit"])
    assert_equal([3, 0, 1, 1, 1, 0, 1], results.map { |result| result[1] })
  end

  def test_messages_of_abort_and_sh_go_to_stderr
    dir = "#{ENV["PICORAKE_TESTS"]}/rake"
    output, status = Picorake::Spawn.run([ENV["PICORAKE"], "abort"], chdir: "#{dir}/exits")
    assert_equal(["before\nthe message\n", 1], [output, status])
    output, _status = Picorake::Spawn.run([ENV["PICORAKE"], "fails"], chdir: "#{dir}/sh")
    assert_equal("A=1 sh -c echo before; exit 5\nbefore\npicorake aborted!\nCommand failed with status (5): A=1 sh -c echo before; exit 5\n", output)
  end
end
