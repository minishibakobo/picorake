# Alone in its file because Spawn waits two seconds before SIGKILL
class SpawnSigkillTest < Picotest::Test
  include SpawnHelper

  def test_timeout_sigkills_a_child_that_ignores_sigterm
    dir = make_tmpdir
    error = nil
    ms = elapsed_ms do
      error = timeout_error_of do
        Picorake::Spawn.run(["/usr/bin/perl", "-e", pid_script('$SIG{TERM} = "IGNORE"; ')], chdir: dir, timeout_ms: 500)
      end
    end
    alive = child_alive?(dir)
    remove_tmpdir(dir)
    assert_equal(true, !error.nil?)
    assert_equal(false, alive)
    assert_equal(true, ms >= 2400)
    assert_equal(true, ms < 4000)
  end
end
