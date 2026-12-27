class Dir
  def self.tmpdir
    dir = ENV["TMPDIR"].to_s
    dir.empty? || !File.directory?(dir) ? "/tmp" : File.expand_path(dir)
  end

  # Without a block the directory is left to the caller
  def self.mktmpdir(prefix = "d", parent = nil)
    dir = nil
    until dir
      path = "#{parent || tmpdir}/#{prefix}#{Process.pid}-#{rand(1_000_000_000)}"
      begin
        Dir.mkdir(path, 0700)
        dir = path
      rescue Errno::EEXIST
        dir = nil
      end
    end
    return dir unless block_given?
    begin
      yield dir
    ensure
      FileUtils.rm_rf(dir)
    end
  end

  def self.home
    ENV["HOME"]
  end unless respond_to?(:home)
end
