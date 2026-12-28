# File::Stat of PicoRuby 4.1.0 gives the time of a file in seconds. The stat command knows more
module Picorake
  # What prints the seconds, then the time with its part below a second: GNU's stat, then BSD's
  STAT_FORMATS = [["-c", "%Y %y"], ["-f", "%m %Fm"]]
  # as many names as fit on a command line
  STAT_NAMES = 500

  def self.file_microseconds(names)
    times = {}
    names.select { |name| File.exist?(name) }.each_slice(STAT_NAMES) do |files|
      lines = stat_lines(files)
      return nil if lines.nil?
      files.each_with_index { |file, i| times[file] = stat_microseconds(lines[i]) }
    end
    names.map { |name| times[name] }
  end

  # "1700000000 2023-11-14 22:13:20.123456789 +0000" and "1700000000 1700000000.123456789"
  def self.stat_microseconds(line)
    fraction = line.split(".")[1].to_s[0, 6]
    fraction.size == 6 ? line.to_i * 1_000_000 + fraction.to_i : nil
  end

  # One line for each file, or nil when there is no such stat
  def self.stat_lines(files)
    (STATE[:stat_format] ? [STATE[:stat_format]] : STAT_FORMATS).each do |format|
      lines = output_lines(["stat", "-L", *format, "--", *files])
      next unless lines && lines.size == files.size
      STATE[:stat_format] = format
      return lines
    end
    nil
  end

  # What the command printed, or nil when it failed. No shell reads the arguments
  def self.output_lines(argv)
    reader, writer = IO.pipe
    pid = Process.spawn([argv[0], argv[0]], *argv[1..-1], in: "/dev/null", out: writer, err: "/dev/null")
    writer.close
    output = reader.read.to_s
    Process.wait2(pid)[1].success? ? output.split("\n") : nil
  rescue SystemCallError
    nil
  ensure
    [reader, writer].each { |io| io.close if io && !io.closed? }
  end

  self.fine_stamper = Proc.new { |names| file_microseconds(names) }
end
