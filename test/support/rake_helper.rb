# The Rakefiles in test/rake, run by CRuby's rake and by picorake. Both must print
# the same, exit with the same status and leave the same files.
module RakeHelper
  def setup
    @tmp = "/tmp/picorake_rake_test_#{Time.now.to_i}_#{rand(1_000_000)}"
  end

  def teardown
    Picorake::Spawn.run(["/bin/rm", "-rf", @tmp])
  end

  # The runs that print nothing. Any other empty output means that nothing ran
  QUIET = [["clean"], ["clobber"], ["none"]]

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
    expected.each_with_index do |result, i|
      assert_equal([name, result[0], false], [name, result[0], result[2].empty?]) unless QUIET.include?(result[0])
      assert_equal(result, actual[i])
    end
    expected
  end
end
