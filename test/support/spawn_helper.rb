# What the tests of Picorake::Spawn share
module SpawnHelper
  PRINTF = "/usr/bin/printf"
  INODE = ["/usr/bin/perl", "-e", 'print((stat $ARGV[0])[1])']
  PROCESS_GROUP = 'print getpgrp() == getpgrp(getppid()) ? "same" : "own"'

  def make_tmpdir
    dir, status = Picorake::Spawn.run(["/usr/bin/mktemp", "-d"])
    assert_equal(0, status)
    dir.strip
  end

  def remove_tmpdir(dir)
    Picorake::Spawn.run(["/bin/rm", "-rf", dir])
  end

  def elapsed_ms
    started = Time.now.to_f
    yield
    ((Time.now.to_f - started) * 1000).to_i
  end

  def timeout_error_of
    error = nil
    begin
      yield
    rescue Picorake::Spawn::TimeoutError => e
      error = e
    end
    error
  end

  def child_alive?(dir)
    pid, _status = Picorake::Spawn.run(["/bin/cat", "pid"], chdir: dir)
    # a killed process stays as a zombie (Z) until init collects it, which is slow in some containers
    state, _status = Picorake::Spawn.run(["ps", "-o", "stat=", "-p", pid.strip])
    !state.strip.empty? && !state.strip.start_with?("Z")
  end

  def pid_script(prefix)
    prefix + 'open F, ">", "pid"; print F $$; close F; sleep 30'
  end
end
