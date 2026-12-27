# The part of FileUtils that Rakefiles use, on the commands of the host
module FileUtils
  def self.const_missing(name)
    return super unless name == :RUBY
    const_set(:RUBY, ENV["RUBY"] || (RbConfig.respond_to?(:ruby) ? RbConfig.ruby : "ruby"))
  end

  def self.__paths(list)
    (list.is_a?(Array) || list.is_a?(Rake::FileList) ? list.to_a.flatten : [list]).map { |path| path.to_s }
  end

  # shown is the command as CRuby shows it for verbose: true
  def self.__run(shown, verbose, argv, paths, force: false)
    $stdout.puts "#{shown} #{paths.join(' ')}" if verbose
    return if paths.empty?
    done = system(*argv, "--", *paths, **(force ? { err: File::NULL } : {}))
    raise Picorake::Error, "#{shown} #{paths.join(' ')} failed" unless done || force
    nil
  end

  def self.mkdir_p(list, verbose: false)
    __run("mkdir -p", verbose, ["mkdir", "-p"], __paths(list))
  end

  def self.touch(list, verbose: false)
    __run("touch", verbose, ["touch"], __paths(list))
  end

  def self.rm_r(list, verbose: false)
    __run("rm -r", verbose, ["rm", "-r"], __paths(list))
  end

  def self.rm_f(list, verbose: false)
    __run("rm -f", verbose, ["rm", "-f"], __paths(list), force: true)
  end

  def self.rm_rf(list, verbose: false)
    __run("rm -rf", verbose, ["rm", "-rf"], __paths(list), force: true)
  end

  def self.remove_entry(path)
    rm_r(path)
  end

  def self.cp(src, dest, verbose: false)
    __run("cp", verbose, ["cp"], __paths(src) << dest.to_s)
  end

  # -H follows a link given as src and keeps the links below it, as CRuby does
  def self.cp_r(src, dest, verbose: false)
    __run("cp -r", verbose, ["cp", "-R", "-H"], __paths(src) << dest.to_s)
  end

  def self.ln_s(src, dest, verbose: false)
    __run("ln -s", verbose, ["ln", "-s"], __paths(src) << dest.to_s)
  end

  def self.ln_sf(src, dest, verbose: false)
    __run("ln -sf", verbose, ["ln", "-sf"], __paths(src) << dest.to_s)
  end

  def self.cd(dir, verbose: false, &block)
    $stdout.puts "cd #{dir}" if verbose
    Dir.chdir(dir.to_s, &block)
  end

  class << self
    alias mkpath mkdir_p
    alias makedirs mkdir_p
    alias rmtree rm_rf
    alias copy cp
    alias chdir cd
  end
end

module Picorake
  # As in rake, these say what they do unless given verbose: false
  module DSL
    private

    def mkdir_p(list, verbose: true)
      FileUtils.mkdir_p(list, verbose: verbose)
    end

    def touch(list, verbose: true)
      FileUtils.touch(list, verbose: verbose)
    end

    def rm_r(list, verbose: true)
      FileUtils.rm_r(list, verbose: verbose)
    end

    def rm_f(list, verbose: true)
      FileUtils.rm_f(list, verbose: verbose)
    end

    def rm_rf(list, verbose: true)
      FileUtils.rm_rf(list, verbose: verbose)
    end

    def cp(src, dest, verbose: true)
      FileUtils.cp(src, dest, verbose: verbose)
    end

    def cp_r(src, dest, verbose: true)
      FileUtils.cp_r(src, dest, verbose: verbose)
    end

    def ln_s(src, dest, verbose: true)
      FileUtils.ln_s(src, dest, verbose: verbose)
    end

    def ln_sf(src, dest, verbose: true)
      FileUtils.ln_sf(src, dest, verbose: verbose)
    end

    def cd(dir, verbose: true, &block)
      FileUtils.cd(dir, verbose: verbose, &block)
    end

    def ruby(*args, **options)
      sh(FileUtils::RUBY, *args, **options)
    end
  end
end
