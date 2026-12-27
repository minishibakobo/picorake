# bin/picoruby-vm builds again when anything the VMs are made from differs, and only then
class VmBuildTest < Picotest::Test
  def setup
    @dir = "/tmp/picorake_vm_build_test_#{Time.now.to_i}_#{rand(1_000_000)}"
    root = File.dirname(ENV["PICORAKE_TESTS"])
    Picorake::Spawn.run(["/bin/mkdir", "-p", @dir])
    # the /. copies what a link leads to, so that the tests never write to the sources
    sh(["bin", "build_config", "mrbgems"].map { |name| "mkdir #{name} && cp -R '#{root}/#{name}/.' #{name}" }.join(" && "))
    @env = {}
  end

  def teardown
    Picorake::Spawn.run(["/bin/rm", "-rf", @dir])
  end

  def sh(script)
    output, status = Picorake::Spawn.run(["/bin/sh", "-c", script], chdir: @dir)
    assert_equal([0, script], [status, script])
    output
  end

  def vm(command)
    Picorake::Spawn.run(["env", *@env.map { |name, value| "#{name}=#{value}" }, "bin/picoruby-vm", command], chdir: @dir)
  end

  def id
    output, status = vm("id")
    assert_equal(0, status)
    output
  end

  def write_command(name, version)
    sh("mkdir -p tools && printf '#!/bin/sh\\necho #{version}\\n' > tools/#{name} && chmod +x tools/#{name}")
  end

  def test_id_is_the_same_when_only_times_differ
    before = id
    sh("find . -type f | xargs touch -t 203001010000")
    assert_equal(before, id)
  end

  def test_id_differs_for_every_source
    seen = [id]
    [
      "echo '# x' >> mrbgems/picorake-stdlib/mrblib/70_rake.rb",
      "echo '/* x */' >> mrbgems/picorake-spawn/src/spawn.c",
      "echo '# x' >> mrbgems/picorake-bin/mrbgem.rake",
      "echo > mrbgems/picorake/mrblib/60_new.rb",
      "mv mrbgems/picorake/mrblib/60_new.rb mrbgems/picorake/mrblib/61_new.rb",
      "rm mrbgems/picorake/mrblib/61_new.rb mrbgems/picorake/mrblib/50_dsl.rb",
      "echo '# x' >> build_config/host.rb",
      "echo '# x' >> bin/picoruby-vm"
    ].each do |change|
      sh(change)
      now = id
      assert_equal([change, false], [change, seen.include?(now)])
      seen << now
    end
  end

  def test_id_differs_for_the_version_the_compiler_and_its_settings
    write_command("cc", "one")
    write_command("ruby", "ruby one")
    @env = { "PATH" => "#{@dir}/tools:#{ENV["PATH"]}", "CC" => "#{@dir}/tools/cc" }
    seen = [id]
    [{ "PICORUBY_SHA" => "0" * 40 }, { "CFLAGS" => "-O0" }, { "LDFLAGS" => "-s" }, { "CC" => "cc" }].each do |change|
      @env = @env.merge(change)
      now = id
      assert_equal([change, false], [change, seen.include?(now)])
      seen << now
    end
    # the same names, other versions
    write_command("cc", "two")
    seen << id
    write_command("ruby", "ruby two")
    seen << id
    assert_equal(seen.uniq.size, seen.size)
  end

  def fake_build
    sh("mkdir -p vendor/picoruby/build/host/bin vendor/picoruby/build/femtoruby/bin && cd vendor/picoruby && git init -q && " \
       "echo build > .gitignore && echo source > source.c && git add . && " \
       "git -c user.name=t -c user.email=t@example.com commit -qm t && touch build/host/bin/picoruby build/femtoruby/bin/femtoruby")
    @env = { "PICORUBY_SHA" => sh("git -C vendor/picoruby rev-parse HEAD").strip }
    File.open("#{@dir}/vendor/.picoruby-vm-sha", "w") { |f| f.puts id }
  end

  def test_stale_only_when_the_built_vms_are_not_of_these_sources
    fake_build
    assert_equal(["", 1], vm("stale"))
    sh("touch vendor/picoruby/source.c mrbgems/picorake/mrblib/*.rb")
    assert_equal(["", 1], vm("stale"))
    {
      "echo '# x' >> mrbgems/picorake/mrblib/20_task.rb" => "cp '#{File.dirname(ENV["PICORAKE_TESTS"])}/mrbgems/picorake/mrblib/20_task.rb' mrbgems/picorake/mrblib",
      "echo changed > vendor/picoruby/source.c" => "echo source > vendor/picoruby/source.c",
      "mv vendor/picoruby/build/host/bin/picoruby x" => "mv x vendor/picoruby/build/host/bin/picoruby",
      "mv vendor/picoruby/build/femtoruby/bin/femtoruby x" => "mv x vendor/picoruby/build/femtoruby/bin/femtoruby",
      "mv vendor/.picoruby-vm-sha x" => "mv x vendor/.picoruby-vm-sha"
    }.each do |change, back|
      sh(change)
      assert_equal([change, 0], [change, vm("stale")[1]])
      sh(back)
      assert_equal([back, 1], [back, vm("stale")[1]])
    end
    sh("git -C vendor/picoruby -c user.name=t -c user.email=t@example.com commit -q --allow-empty -m other")
    assert_equal(0, vm("stale")[1])
  end

  def test_nothing_passes_for_built_without_a_digest
    fake_build
    sh("mkdir -p tools && printf '#!/bin/sh\\nexit 1\\n' > tools/sha256sum && cp tools/sha256sum tools/shasum && chmod +x tools/*")
    @env = @env.merge("PATH" => "#{@dir}/tools:#{ENV["PATH"]}")
    sh(": > vendor/.picoruby-vm-sha")
    assert_equal([1, 2, 2], ["id", "stale", "ensure"].map { |command| vm(command)[1] })
    sh("git init -q . && git add bin && git -c user.name=t -c user.email=t@example.com commit -qm t")
    output, status = Picorake::Spawn.run(["env", *@env.map { |name, value| "#{name}=#{value}" }, "bin/compat", "HEAD"], chdir: @dir)
    assert_equal([2, true], [status, output.include?("not known to be of these sources")])
  end

  def test_a_changed_checkout_is_not_thrown_away
    fake_build
    sh("echo changed > vendor/picoruby/source.c")
    output, status = vm("ensure")
    assert_equal(1, status)
    assert_true(output.include?("was changed after it was built"))
    assert_equal("changed\n", sh("cat vendor/picoruby/source.c"))
  end

  # the settings bin/picoruby-vm gives ccache, with a header that keeps its time and size
  def test_ccache_never_answers_with_an_old_object
    _path, status = Picorake::Spawn.run(["/bin/sh", "-c", "command -v ccache"])
    skip "ccache is not installed, so nothing comes from it" unless status == 0
    settings = File.read("#{@dir}/bin/picoruby-vm")[/export (CCACHE_COMPILERCHECK=.*)/, 1]
    compile = "env CCACHE_DIR=cache #{settings} ccache #{ENV["CC"] || "gcc"}"
    result = "-c a.c -o a.o && #{ENV["CC"] || "gcc"} a.o -o a && ./a"
    sh("printf '#include <stdio.h>\\n#include \"a.h\"\\nint main(void) { printf(\"%%d%%d\", VALUE, OPTION); return 0; }\\n' > a.c")
    write = "echo '#define VALUE %d' > a.h && touch -t 202001010000 a.h"
    assert_equal("10", sh("#{write % 1} && #{compile} -DOPTION=0 #{result}"))
    assert_equal("10", sh("#{write % 1} && #{compile} -DOPTION=0 #{result}"))
    assert_equal("20", sh("#{write % 2} && #{compile} -DOPTION=0 #{result}"))
    assert_equal("21", sh("#{write % 2} && #{compile} -DOPTION=1 #{result}"))
    assert_equal("10", sh("#{write % 1} && #{compile} -DOPTION=0 #{result}"))
  end
end
