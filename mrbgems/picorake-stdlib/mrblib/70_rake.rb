# What Rakefiles call on rake itself. The tasks are picorake's.
module Rake
  Task = Picorake::Task
  FileTask = Picorake::FileTask

  def self.application
    Picorake.application
  end

  # Names and glob patterns, looked up each time the list is read
  class FileList
    include Enumerable

    def self.[](*patterns)
      new(*patterns)
    end

    def initialize(*patterns)
      @patterns = []
      include(*patterns)
    end

    def include(*patterns)
      patterns.each { |pattern| pattern.is_a?(Array) ? include(*pattern) : @patterns << pattern.to_s }
      self
    end
    alias add include

    def to_a
      @patterns.flat_map { |p| p.bytes.any? { |b| [42, 63, 91, 123].include?(b) } ? Dir.glob(p).sort : [p] }.uniq
    end
    alias to_ary to_a

    def each(&block)
      to_a.each(&block)
      self
    end

    def size
      to_a.size
    end

    def empty?
      to_a.empty?
    end

    def inspect
      to_a.inspect
    end
  end

  # A task that runs CRuby on test files
  class TestTask
    LOADER = "ARGV.replace(ARGV.select { |a| next true if a.start_with?('-'); " \
             "path = File.expand_path(a); " \
             "abort \"\\nFile does not exist: \#{path}\\n\\n\" unless File.exist?(path); require path; false })"

    attr_accessor :name, :libs, :pattern, :options, :verbose, :warning, :ruby_opts, :description, :deps
    attr_writer :test_files

    def initialize(name = :test)
      name, deps = name.to_a[0] if name.is_a?(Hash)
      @name = name
      @deps = deps || []
      @libs = ["lib"]
      @warning = true
      @verbose = false
      @ruby_opts = []
      @description = name == :test ? "Run tests" : "Run tests for #{name}"
      yield self if block_given?
      @pattern = "test/test*.rb" if @pattern.nil? && @test_files.nil?
      Picorake.application.desc(@description)
      Picorake.define_task(Picorake::Task, @name => @deps) { run }
    end

    private

    def run
      argv = [FileUtils::RUBY]
      argv << "-w" if @warning
      argv << "-I#{@libs.to_a.join(':')}" unless @libs.empty?
      argv.concat(@ruby_opts)
      argv.concat(["-e", LOADER, "--"]).concat(files).concat(arguments)
      $stdout.flush
      $stderr.puts argv.join(" ") if @verbose
      return if system(*argv)
      raise Picorake::Error, "Command failed with status (#{$?.exitstatus})"
    end

    def files
      return FileList[ENV["TEST"].split(",")].to_a if ENV["TEST"]
      @test_files.to_a + (@pattern ? FileList[@pattern].to_a : [])
    end

    def arguments
      options = ENV["TESTOPTS"] || ENV["TESTOPT"] || ENV["TEST_OPTS"] || ENV["TEST_OPT"] || @options || ""
      words = Shellwords.split(options)
      words << "-v" if @verbose && !words.include?("-v")
      words
    end
  end

  # What require "rake/clean" defines
  def self.define_clean
    Object.const_set(:CLEAN, FileList["**/*~", "**/*.bak"])
    Object.const_set(:CLOBBER, FileList.new)
    application.desc("Remove any temporary products.")
    Picorake.define_task(Task, :clean) { remove(CLEAN) }
    application.desc("Remove any generated files.")
    Picorake.define_task(Task, clobber: [:clean]) { remove(CLOBBER) }
  end

  def self.remove(list)
    list.each { |path| FileUtils.rm_r(path) if File.exist?(path) || File.symlink?(path) }
  end
end

module Picorake
  class Task
    def self.[](name)
      Picorake.application[name]
    end

    def self.task_defined?(name)
      !Picorake.application.lookup(name).nil?
    end

    def reenable
      application.forget_invoked(self)
    end
  end

  # A directory is made when it is missing. What is put in it later does not make it newer.
  class DirectoryTask < FileTask
    def needed?(args = nil)
      stamp(args).nil?
    end

    def timestamp(args = nil)
      stamp(args) ? 0 : LATE
    end
  end

  module DSL
    private

    def directory(*args, &block)
      task = Picorake.define_task(DirectoryTask, *args)
      task.enhance { |t| mkdir_p t.name } if task.actions.empty?
      task.enhance(&block) if block
      task
    end
  end
end

FileList = Rake::FileList

$LOADED_FEATURES.concat(%w[fileutils open3 rake rake/testtask shellwords timeout tmpdir])
$LOADED_FEATURES << "rbconfig" unless $LOADED_FEATURES.include?("rbconfig")

module Kernel
  alias __picorake_require require

  # rake/clean defines tasks, so it is read into the application at hand.
  # picoruby-picotest/mrblib/picotest.rb loads its runner under CRuby only, while
  # Rakefiles require it for the runner, which PicoRuby runs as well.
  def require(name)
    if name == "rake/clean"
      return false if Rake::Task.task_defined?("clobber")
      Rake.define_clean
      return true
    end
    loaded = __picorake_require(name)
    if name.end_with?("/mrblib/picotest.rb") && !Picotest.const_defined?(:Runner)
      ["test", "runner"].each { |part| __picorake_require("#{name[0..-4]}/#{part}.rb") }
    end
    loaded
  end
  private :require, :__picorake_require
end
