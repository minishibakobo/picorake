class RakeTasklibCliTest < Picotest::Test
  include RakeHelper

  def test_clean_and_clobber
    results = assert_same_as_rake("clean", [], ["clean"], ["clobber"], ["clobber"])
    assert_equal([0, 0, 0, 0], results.map { |result| result[1] })
  end

  def test_test_task
    results = assert_same_as_rake("testtask", [], ["verbose"], ["failing"], ["test", "TEST=test/sub/two_test.rb"], ["test", "TESTOPTS=-x --name=a"])
    assert_equal([0, 0, 1, 0, 0], results.map { |result| result[1] })
  end

  def test_sh_with_an_environment_and_the_ruby_it_starts
    results = assert_same_as_rake("sh", [], ["fails"])
    assert_equal([0, 1], results.map { |result| result[1] })
  end
end
