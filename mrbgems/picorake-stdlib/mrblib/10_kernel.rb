# What PicoRuby 4.1.0 lacks or does differently in Kernel, Process, IO, File and
# RbConfig, as far as Rakefiles use it
module Picorake
  # CRuby's, as uname spells it: "arm64-darwin", not "arm64-Darwin"
  Object.const_set(:RUBY_PLATFORM, RUBY_PLATFORM.downcase)

  # The ruby on PATH that is not PicoRuby. A Rakefile names it by RbConfig.ruby
  # to run what needs CRuby, such as minitest.
  def self.cruby
    ENV["PATH"].to_s.split(":").each do |dir|
      path = File.expand_path("ruby", dir)
      next unless File.file?(path) && File.executable?(path)
      return path unless File.basename(File.realpath(path)).include?("picoruby")
    end
    nil
  end

  def self.real_ruby(path, dir, search)
    file = File.realpath(path)
    return path if File.basename(file).start_with?("ruby") && File.open(file) { |f| f.read(2) } != "#!"
    script = "print RbConfig.ruby if RUBY_ENGINE == 'ruby'"
    real = IO.popen([{ "PATH" => search }, path, "-e", script], chdir: dir, err: File::NULL) { |io| io.read }.to_s
    real.empty? ? path : real
  end

  # The options of system and spawn without chdir:, and what the block answers in
  # that directory. As in CRuby, the files of the redirections are not looked up there.
  def self.in_directory(args)
    options = args.last
    return yield(args) unless args.size > 1 && options.is_a?(Hash) && options.has_key?(:chdir)
    options = options.dup
    dir = options.delete(:chdir)
    options.each do |key, value|
      options[key] = File.expand_path(value) if value.is_a?(String)
      options[key] = [File.expand_path(value[0]), *value[1..-1]] if value.is_a?(Array) && value[0].is_a?(String)
    end
    args = args[0..-2]
    args << options unless options.empty?
    Dir.chdir(dir) { yield(args) }
  end

  # The command line for the shell that runs what popen was given as an Array
  def self.popen_line(command, chdir, err)
    command = command.dup
    env = command[0].is_a?(Hash) ? command.shift : {}
    line = "exec #{Shellwords.join(env_argv(env) + command)}"
    line = "cd #{Shellwords.escape(chdir)} && #{line}" if chdir
    case err
    when nil then line
    when String then "#{line} 2>#{Shellwords.escape(File.expand_path(err))}"
    when [:child, :out] then "#{line} 2>&1"
    else raise ArgumentError, "popen takes a path or [:child, :out] for err:"
    end
  end

  # The words before a command that run it with the variables of env, nil removing one
  def self.env_argv(env)
    return [] if env.empty?
    removed = env.select { |_name, value| value.nil? }.keys.flat_map { |name| ["-u", name] }
    ["env", *removed, *env.reject { |_name, value| value.nil? }.map { |name, value| "#{name}=#{value}" }]
  end
end

module RbConfig
  CONFIG = {} unless const_defined?(:CONFIG)

  if (path = Picorake.cruby)
    CONFIG["bindir"] = File.dirname(path)
    CONFIG["ruby_install_name"] = "ruby"
    CONFIG["EXEEXT"] = ""
    @cruby_start = [path, Dir.pwd, "#{ENV["PATH"]}"]

    def self.ruby
      @cruby ||= Picorake.real_ruby(*@cruby_start)
    end

    def CONFIG.[](name)
      name == "bindir" ? File.dirname(RbConfig.ruby) : super
    end
  end
end

# ENV of PicoRuby 4.1.0 hands the name and the value to setenv without ending them, so a
# String that is a part of a longer one goes on to the longer one's end. A new String does not.
class << ENV
  alias __picorake_set []=
  alias __picorake_delete delete

  def []=(name, value)
    __picorake_set("#{name}", value.nil? ? nil : "#{value}")
  end

  def delete(name)
    __picorake_delete("#{name}")
  end
end

module Process
  class << self
    alias __picorake_spawn spawn

    def spawn(*args)
      Picorake.in_directory(args) { |rest| __picorake_spawn(*rest) }
    end
  end
end

module Kernel
  alias __picorake_system system
  alias __picorake_exec exec if Object.new.respond_to?(:exec, true)

  def system(*args)
    Picorake.in_directory(args) { |rest| __picorake_system(*rest) }
  end

  def spawn(*args)
    Process.spawn(*args)
  end

  def exec(*args)
    if args[0].is_a?(Hash)
      args.shift.each { |name, value| value.nil? ? ENV.delete(name) : ENV[name] = value }
    end
    __picorake_exec(*args)
  end

  def abort(message = nil)
    $stdout.flush
    $stderr.puts message if message
    raise SystemExit.new(1, message || "exit")
  end

  private :system, :spawn, :exec, :abort
end

class IO
  class << self
    alias __picorake_popen popen

    def popen(command, mode = "r", chdir: nil, err: nil, **options, &block)
      if command.is_a?(Array)
        command = Picorake.popen_line(command, chdir, err)
      else
        options[:chdir] = chdir if chdir
        options[:err] = err if err
      end
      options.empty? ? __picorake_popen(command, mode, &block) : __picorake_popen(command, mode, **options, &block)
    end
  end
end

class File
  class << self
    alias __picorake_foreach foreach

    def foreach(*args, &block)
      block ? __picorake_foreach(*args, &block) : readlines(*args).each
    end
  end
end

if Object.const_defined?(:Rational)
  class Time
    def to_r
      Rational(to_i * 1_000_000 + usec, 1_000_000)
    end unless method_defined?(:to_r)
  end
end
