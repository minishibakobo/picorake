module Picorake
  module DSL
    private

    def sh(*argv, chdir: nil, timeout_ms: nil)
      Picorake.sh(argv, chdir, timeout_ms)
    end
  end

  def self.sh(argv, chdir, timeout_ms)
    env = argv[0].is_a?(Hash) ? argv.shift : {}
    if argv.empty? || !argv.all? { |a| a.is_a?(String) }
      raise ArgumentError, "sh takes the command and each argument as separate Strings"
    end
    if argv.size == 1 && argv[0].bytes.any? { |b| b == 32 || b == 9 || b == 10 }
      raise ArgumentError, "sh does not run shell strings: pass the command and each argument separately, or \"sh\", \"-c\" and the string"
    end
    shown = (env.empty? ? argv : [env.map { |name, value| "#{name}=#{value}" }.join(" "), *argv]).join(" ")
    argv = env_argv(env) + argv
    $stdout.flush
    $stderr.puts shown
    status = if const_defined?(:Spawn)
      Spawn.run(argv, out: :inherit, err: :inherit, chdir: chdir, timeout_ms: timeout_ms)
    else
      system_status(argv, chdir, timeout_ms)
    end
    raise Error, "Command failed with status (#{status}): #{shown}" unless status == 0
    true
  end

  # For a VM without picorake-spawn, on Kernel#system. It cannot put the command
  # in a process group of its own, which stopping it at a timeout needs.
  def self.system_status(argv, chdir, timeout_ms)
    raise ArgumentError, "timeout_ms needs a VM built with picorake-spawn" if timeout_ms
    return Dir.chdir(chdir) { system_status(argv, nil, nil) } if chdir
    # [path, argv0] keeps a command without arguments away from the shell
    started = system([argv[0], argv[0]], *argv[1..-1], in: "/dev/null")
    raise Error, "#{argv[0]}: command could not be started" if started.nil?
    $?.exitstatus || 128 + $?.termsig
  end
end
