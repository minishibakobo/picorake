class SpawnTimeoutTest < Picotest::Test
  include SpawnHelper

  def test_without_a_timeout_the_child_stays_in_the_callers_process_group
    output, status = Picorake::Spawn.run(["/usr/bin/perl", "-e", PROCESS_GROUP])
    assert_equal(0, status)
    assert_equal("same", output)
  end

  def test_with_a_timeout_the_child_runs_in_its_own_process_group
    output, status = Picorake::Spawn.run(["/usr/bin/perl", "-e", PROCESS_GROUP], timeout_ms: 10_000)
    assert_equal(0, status)
    assert_equal("own", output)
  end

  def test_invalid_timeout_raises_argument_error
    assert_raise(ArgumentError) { Picorake::Spawn.run(["/bin/cat"], timeout_ms: 0) }
    assert_raise(ArgumentError) { Picorake::Spawn.run(["/bin/cat"], timeout_ms: -5) }
    assert_raise(ArgumentError) { Picorake::Spawn.run(["/bin/cat"], timeout_ms: "100") }
    assert_raise(ArgumentError) { Picorake::Spawn.run(["/bin/cat"], timeout_ms: 1.5) }
    assert_raise(ArgumentError) { Picorake::Spawn.pipeline([["/bin/cat"]], timeout_ms: 0) }
  end

  def test_timeout_error_is_a_spawn_error
    assert_equal(true, Picorake::Spawn::TimeoutError.ancestors.include?(Picorake::Spawn::Error))
  end

  def test_timeout_kills_a_long_running_child
    error = nil
    ms = elapsed_ms { error = timeout_error_of { Picorake::Spawn.run(["/bin/sleep", "5"], timeout_ms: 300) } }
    assert_equal(true, !error.nil?)
    assert_equal("/bin/sleep: timed out after 300 ms", error.message)
    assert_equal(true, ms >= 250)
    assert_equal(true, ms < 1500)
  end

  def test_timeout_leaves_no_child_behind
    dir = make_tmpdir
    error = timeout_error_of do
      Picorake::Spawn.run(["/usr/bin/perl", "-e", pid_script("")], chdir: dir, timeout_ms: 500)
    end
    alive = child_alive?(dir)
    remove_tmpdir(dir)
    assert_equal(true, !error.nil?)
    assert_equal(false, alive)
  end

  def test_timeout_kills_grandchildren_in_the_process_group
    dir = make_tmpdir
    script = 'if (fork) { sleep 30 } else { open F, ">", $ARGV[0]; print F $$; close F; sleep 30 }'
    error = timeout_error_of do
      Picorake::Spawn.run(["/usr/bin/perl", "-e", script, "pid"], chdir: dir, timeout_ms: 500)
    end
    Picorake::Spawn.run(["/bin/sleep", "0.3"])
    alive = child_alive?(dir)
    remove_tmpdir(dir)
    assert_equal(true, !error.nil?)
    assert_equal(false, alive)
  end

  def test_timeout_not_reached_returns_normally
    output, status = Picorake::Spawn.run([PRINTF, "%s", "fast"], timeout_ms: 5000)
    assert_equal(0, status)
    assert_equal("fast", output)
    output, status = Picorake::Spawn.run(["/bin/cat"], stdin: "abc", timeout_ms: 5000)
    assert_equal(0, status)
    assert_equal("abc", output)
  end

  def test_timeout_with_stdin_large_input_returns_normally
    data = "0123456789abcdef" * 80_000
    output, status = Picorake::Spawn.run(["/bin/cat"], stdin: data, timeout_ms: 20_000)
    assert_equal(0, status)
    assert_equal(true, output == data)
  end

  def test_timeout_when_output_is_closed_but_the_child_keeps_running
    error = nil
    ms = elapsed_ms do
      error = timeout_error_of do
        Picorake::Spawn.run(["/usr/bin/perl", "-e", 'close STDOUT; close STDERR; sleep 30'], timeout_ms: 300)
      end
    end
    assert_equal(true, !error.nil?)
    assert_equal(true, ms < 1500)
  end

  def test_pipeline_timeout_kills_every_command
    dir = make_tmpdir
    error = nil
    ms = elapsed_ms do
      error = timeout_error_of do
        Picorake::Spawn.pipeline([["/usr/bin/perl", "-e", pid_script("")], ["/bin/sleep", "5"]], chdir: dir, timeout_ms: 300)
      end
    end
    alive = child_alive?(dir)
    remove_tmpdir(dir)
    assert_equal(true, !error.nil?)
    assert_equal("/usr/bin/perl: timed out after 300 ms", error.message)
    assert_equal(false, alive)
    assert_equal(true, ms < 1500)
  end

  def test_pipeline_timeout_not_reached_returns_normally
    output, statuses = Picorake::Spawn.pipeline([[PRINTF, "%s", "abc"], ["/usr/bin/tr", "a-z", "A-Z"]], timeout_ms: 5000)
    assert_equal("ABC", output)
    assert_equal([0, 0], statuses)
  end

  def test_out_inherit_with_timeout_raises
    error = nil
    ms = elapsed_ms { error = timeout_error_of { Picorake::Spawn.run(["/bin/sleep", "5"], out: :inherit, timeout_ms: 300) } }
    assert_equal(true, !error.nil?)
    assert_equal(true, ms < 1500)
  end

  def test_out_inherit_with_timeout_not_reached_returns_status
    assert_equal(0, Picorake::Spawn.run(["/usr/bin/true"], out: :inherit, timeout_ms: 5000))
    assert_equal(1, Picorake::Spawn.run(["/usr/bin/false"], out: :inherit, timeout_ms: 5000))
  end

  def test_stdin_from_consumer_honours_timeout
    error = nil
    ms = elapsed_ms do
      error = timeout_error_of do
        Picorake::Spawn.run(["/bin/sleep", "5"], stdin_from: [[[PRINTF, "%s", "x"]]], out: :inherit, timeout_ms: 300)
      end
    end
    assert_equal(true, !error.nil?)
    assert_equal(true, ms < 1500)
  end
end
