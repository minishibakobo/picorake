class OneTest < Picotest::Test
  def test_one
    assert_equal(ENV["FAILS"] ? 2 : 1, 1)
  end
end
