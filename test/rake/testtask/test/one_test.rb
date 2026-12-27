require "helped" if $LOAD_PATH.any? { |dir| dir.end_with?("other") }
puts "one #{RUBY_ENGINE} #{defined?(HELPED) && HELPED} #{ARGV.inspect}"
