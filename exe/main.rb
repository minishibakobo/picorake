%w[picorake picorake-cli picorake-stdlib picorake-bin].each do |gem|
  Dir[File.join(__dir__, "..", "mrbgems", gem, "mrblib", "*.rb")].sort.each { |file| load File.expand_path(file) }
end
exit(Picorake::CLI.run(ARGV))
