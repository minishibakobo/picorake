module Picorake
  class CLI
    RAKEFILES = ["rakefile", "Rakefile", "rakefile.rb", "Rakefile.rb"]

    def self.run(argv)
      new.run(argv)
    end

    def self.mtime(path)
      return nil unless File.exist?(path)
      # picoruby-wasm has no File::Stat
      return File.open(path) { |f| f.mtime }.to_i unless File.const_defined?(:Stat)
      File::Stat.new(path).mtime.to_i
    end

    def self.env_name?(name)
      return false if name.empty?
      name.bytes.all? { |b| b == 95 || (48 <= b && b <= 57) || (65 <= b && b <= 90) || (97 <= b && b <= 122) }
    end

    def self.parse_target(arg)
      open = arg.index("[")
      return [arg, []] unless open && arg.end_with?("]")
      [arg[0, open], arg[(open + 1)..-2].split(",")]
    end

    def run(argv)
      files = RAKEFILES
      list = false
      dry = false
      targets = []
      env = []
      i = 0
      while i < argv.size
        arg = argv[i]
        if arg == "-f"
          i += 1
          return usage_error("-f needs a file") if argv[i].nil?
          files = [argv[i]]
        elsif arg == "-T"
          list = true
        elsif arg == "-n"
          dry = true
        elsif arg.start_with?("-")
          return usage_error("invalid option: #{arg}")
        elsif (eq = arg.index("=")) && CLI.env_name?(arg[0, eq])
          env << ["#{arg[0, eq]}", arg[(eq + 1)..-1]]
        else
          targets << CLI.parse_target(arg)
        end
        i += 1
      end
      saved = env.map { |name, _value| [name, ENV[name]] }
      env.each { |name, value| ENV[name] = value }
      Picorake.file_stamper = Proc.new { |path| CLI.mtime(path) }
      Picorake.application = Picorake::Application.new
      @original_dir = nil
      begin
        execute(files, list, dry, targets)
      ensure
        Dir.chdir(@original_dir) if @original_dir
        saved.reverse.each { |name, value| value.nil? ? ENV.delete(name) : ENV[name] = value }
      end
    end

    private

    def usage_error(message)
      $stderr.puts "picorake: #{message}"
      $stderr.puts "usage: picorake [-f FILE] [-T] [-n] [NAME=VALUE ...] [TASK[ARG,...] ...]"
      1
    end

    # [path, directory] of the first of files found in the current directory or the nearest parent
    def find_rakefile(files)
      # an absolute -f also works on a VM without Dir
      return File.exist?(files[0]) ? [files[0], nil] : nil if files[0].start_with?("/")
      dir = Dir.pwd
      loop do
        files.each do |file|
          path = "#{dir == '/' ? '' : dir}/#{file}"
          return [path, dir] if File.exist?(path)
        end
        return nil if File.dirname(dir) == dir
        dir = File.dirname(dir)
      end
    end

    # Dir.glob is not on mruby/c
    def rakelib_files(dir)
      rakelib = "#{dir == '/' ? '' : dir}/rakelib"
      return [] unless Dir.exist?(rakelib)
      names = []
      Dir.open(rakelib) { |entries| entries.each { |name| names << name if name.end_with?(".rake") } }
      names.sort.map { |name| "#{rakelib}/#{name}" }
    end

    def execute(files, list, dry, targets)
      app = Picorake.application
      path, dir = find_rakefile(files)
      raise Error, "No Rakefile found (looking for: #{files.join(', ')})" if path.nil?
      if dir && dir != Dir.pwd
        @original_dir = Dir.pwd
        Dir.chdir(dir)
        $stderr.puts "(in #{Dir.pwd})"
      end
      app.load(path)
      rakelib_files(dir || Dir.pwd).each { |file| app.load(file) } if dir || Object.const_defined?(:Dir)
      return print_tasks(app) if list
      targets << ["default", []] if targets.empty?
      return print_plan(app, targets) if dry
      app.run do
        targets.each { |name, values| app[name].invoke(*values) }
      end
      0
    rescue Exception => e
      $stdout.flush if $stdout.respond_to?(:flush)
      # exit in a task ends the run with its status, as in rake. Not every VM has SystemExit
      return e.status if e.class.to_s == "SystemExit"
      $stderr.puts "picorake aborted!"
      $stderr.puts e.message
      1
    end

    def print_tasks(app)
      rows = app.tasks.select { |t| t.comment }.map do |t|
        names = t.arg_names
        [names.empty? ? t.name : "#{t.name}[#{names.join(',')}]", t.comment]
      end
      width = rows.map { |r| r[0].size }.max || 0
      rows.each { |label, comment| puts "picorake #{label.ljust(width)}  # #{comment}" }
      0
    end

    def print_plan(app, targets)
      targets.each do |name, values|
        task = app[name]
        hash = {}
        task.arg_names.each_with_index { |n, idx| hash[n] = values[idx] }
        app.plan(name, hash).each { |t, _args| puts "** Execute (dry run) #{t.name}" }
      end
      0
    end
  end
end
