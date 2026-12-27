# The scripts around the tests, with stand-ins for what they start
class ScriptsTest < Picotest::Test
  def setup
    @dir = "/tmp/picorake_scripts_test_#{Time.now.to_i}_#{rand(1_000_000)}"
    @root = File.dirname(ENV["PICORAKE_TESTS"])
    Picorake::Spawn.run(["/bin/mkdir", "-p", "#{@dir}/bin"])
  end

  def teardown
    Picorake::Spawn.run(["/bin/rm", "-rf", @dir])
  end

  def sh(script)
    Picorake::Spawn.run(["/bin/sh", "-c", script], chdir: @dir)
  end

  def assert_sh(script)
    output, status = sh(script)
    assert_equal([script, 0, output], [script, status, output])
    output
  end

  def test_r2p2_files_writes_the_command_for_the_shell
    assert_sh("'#{@root}/bin/r2p2-files' out")
    assert_equal("Picorake::CLI.run(ARGV)\n", File.read("#{@dir}/out/bin/picorake"))
    assert_equal(2, sh("'#{@root}/bin/r2p2-files'")[1])
  end

  # what git gives the hook on its stdin for one pushed branch
  def push(local, remote)
    sh("echo refs/heads/a #{local} refs/heads/a #{remote} | '#{@root}/.githooks/pre-push'")
  end

  def commit
    assert_sh("git add . && git -c user.name=t -c user.email=t@example.com commit -qm t --allow-empty && git rev-parse HEAD").strip
  end

  def test_pre_push_stops_a_push_whose_tests_fail
    assert_sh("git init -q .")
    names = ["test", "compat"]
    names.each { |name| assert_sh("printf '#!/bin/sh\\necho ran-#{name}\\nexit $(cat .git/status-#{name})\\n' > bin/#{name} && chmod +x bin/#{name}") }
    base = commit
    assert_sh("echo 1 > bin/code")
    code = commit
    assert_sh("echo text > README.md")
    text = commit
    set = ->(test, compat) { assert_sh("echo #{test} > .git/status-test && echo #{compat} > .git/status-compat") }
    set.call(0, 0)
    assert_equal(0, push(code, base)[1])
    set.call(1, 0)
    assert_equal([1, true], [push(code, base)[1], push(code, base)[0].include?("ran-test")])
    set.call(0, 1)
    assert_equal([1, true], [push(code, base)[1], push(code, base)[0].include?("ran-compat")])
    # a new branch, and one whose remote commit is not here, are checked whole
    assert_equal([1, 1], [push(text, "0" * 40)[1], push(text, "1" * 40)[1]])
    # neither text alone nor a deleted branch runs the tests
    assert_equal([0, 0], [push(text, code)[1], push("0" * 40, code)[1]])
    set.call(0, 0)
    assert_sh("echo 2 > bin/code")
    output, status = push(code, base)
    assert_equal([1, true], [status, output.include?("uncommitted changes")])
  end
end
