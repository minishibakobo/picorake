class RakeTasklibCliTest < Picotest::Test
  include RakeHelper

  def test_clean_and_clobber
    results = assert_same_as_rake("clean", [], ["clean"], ["clobber"], ["clobber"])
    assert_equal([0, 0, 0, 0], results.map { |result| result[1] })
  end

  def test_test_task
    results = assert_same_as_rake("testtask", [], ["verbose"], ["failing"], ["test", "TEST=test/sub/two_test.rb"], ["test", "TESTOPTS=-x --name=a"], ["none"])
    assert_equal([0, 0, 1, 0, 0, 0], results.map { |result| result[1] })
  end

  def test_sh_with_an_environment_and_the_ruby_it_starts
    results = assert_same_as_rake("sh", [], ["fails"])
    assert_equal([0, 1], results.map { |result| result[1] })
  end

  # rbenv installs PicoRuby with a ruby that is a link to it
  def test_the_ruby_of_a_rakefile_is_not_picoruby
    script = "mkdir -p pico cruby none && ln -s '#{ENV["PICORAKE_VM"]}' pico/ruby && printf '#!/bin/sh\\n' > cruby/ruby && chmod +x cruby/ruby && " \
             "echo 'puts RbConfig.ruby, FileUtils::RUBY, RbConfig::CONFIG[\"bindir\"]; task :default' > Rakefile"
    Picorake::Spawn.run(["/bin/mkdir", "-p", @tmp])
    assert_equal(["", 0], Picorake::Spawn.run(["/bin/sh", "-c", script], chdir: @tmp))
    env = ["env", "-u", "RUBY", "PATH=#{@tmp}/none:#{@tmp}/pico:#{@tmp}/cruby:/usr/bin:/bin"]
    output, status = Picorake::Spawn.run([*env, ENV["PICORAKE"]], chdir: @tmp)
    assert_equal(["#{@tmp}/cruby/ruby\n#{@tmp}/cruby/ruby\n#{@tmp}/cruby\n", 0], [output, status])
  end

  def test_the_ruby_of_a_rakefile_is_the_one_behind_a_shim
    script = "mkdir -p shims && real=$(ruby -e 'print RbConfig.ruby') && printf '#!/bin/sh\\nexec \"%s\" \"$@\"\\n' \"$real\" > shims/ruby && chmod +x shims/ruby && " \
             "echo 'puts RbConfig.ruby, FileUtils::RUBY, RbConfig::CONFIG[\"bindir\"]; task :default' > Rakefile && printf %s \"$real\""
    Picorake::Spawn.run(["/bin/mkdir", "-p", @tmp])
    real, status = Picorake::Spawn.run(["/bin/sh", "-c", script], chdir: @tmp)
    assert_equal(0, status)
    output, status = Picorake::Spawn.run(["env", "-u", "RUBY", "PATH=#{@tmp}/shims:/usr/bin:/bin", ENV["PICORAKE"]], chdir: @tmp)
    assert_equal(["#{real}\n#{real}\n#{File.dirname(real)}\n", 0], [output, status])
  end
end
