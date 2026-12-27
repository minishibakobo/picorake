module Timeout
  class Error < RuntimeError; end

  # The block runs in a thread. One that is busy in C, and not waiting for a child, sleeping
  # or running Ruby, is not interrupted.
  def self.timeout(seconds, error = Error, message = "execution expired")
    return yield if seconds.nil? || seconds == 0
    raised = nil
    thread = Thread.new do
      yield
    rescue Exception => e
      raised = e
      nil
    end
    unless thread.join(seconds)
      thread.kill
      raise error, message
    end
    raise raised if raised
    thread.value
  end
end
