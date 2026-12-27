# The output goes through files, so that a child never waits for the other stream to be read
module Open3
  def self.capture2(*command, **options)
    __capture(command, options) { |dir| { out: "#{dir}/out" } }
  end

  def self.capture2e(*command, **options)
    __capture(command, options) { |dir| { [:out, :err] => "#{dir}/out" } }
  end

  def self.capture3(*command, **options)
    __capture(command, options) { |dir| { out: "#{dir}/out", err: "#{dir}/err" } }
  end

  # The options are those of Process.spawn. There is no stdin_data:.
  def self.__capture(command, options)
    Dir.mktmpdir("open3-") do |dir|
      redirects = yield(dir)
      status = Process.wait2(Process.spawn(*command, options.merge(redirects)))[1]
      [*redirects.values.map { |path| File.read(path) }, status]
    end
  end
end
