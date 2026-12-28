module Picorake
  class Error < StandardError; end

  # The timestamp of what is missing: later than any other. Timestamps are in epoch microseconds
  LATE = 9_000_000_000_000_000_000
  STATE = {}

  def self.application
    STATE[:application] ||= Application.new
  end

  def self.application=(app)
    STATE[:application] = app
  end

  def self.define_task(klass, *args, &block)
    application.define_task(klass, *args, &block)
  end
end
