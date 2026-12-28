class StampedFileTask < Picorake::FileTask
  def self.stamps
    @stamps ||= {}
  end

  def stamp(args = nil)
    key = args && args[:item_id] ? "#{name}@#{args[:item_id]}" : name
    self.class.stamps[key]
  end
end

class FileTaskTest < Picotest::Test
  def setup
    @app = Picorake::Application.new
    @log = []
    StampedFileTask.stamps.clear
  end

  def file(*args, &block)
    @app.define_task(StampedFileTask, *args, &block)
  end

  def stamps
    StampedFileTask.stamps
  end

  def test_core_stamp_is_nil
    task = @app.define_task(Picorake::FileTask, "x")
    assert_nil(task.stamp)
    assert_equal(true, task.needed?)
    assert_equal(Picorake::LATE, task.timestamp)
  end

  def test_late_is_larger_than_any_epoch
    assert_equal(true, Picorake::LATE > 4_102_444_800 * 1_000_000)
  end

  def test_missing_is_needed
    task = file("out")
    assert_equal(true, task.needed?)
    assert_equal(Picorake::LATE, task.timestamp)
  end

  def test_existing_without_prerequisites_is_not_needed
    stamps["out"] = 100
    task = file("out")
    assert_equal(false, task.needed?)
    assert_equal(100_000_000, task.timestamp)
  end

  def test_older_prerequisite_is_not_needed
    stamps["out"] = 200
    stamps["src"] = 100
    file("src")
    task = file("out" => "src")
    assert_equal(false, task.needed?)
  end

  def test_newer_prerequisite_is_needed
    stamps["out"] = 100
    stamps["src"] = 200
    file("src")
    task = file("out" => "src")
    assert_equal(true, task.needed?)
  end

  def test_missing_prerequisite_is_needed
    stamps["out"] = 100
    file("src")
    task = file("out" => "src")
    assert_equal(true, task.needed?)
  end

  def test_plain_task_prerequisite_is_needed
    stamps["out"] = 100
    @app.define_task(Picorake::Task, "gen")
    task = file("out" => "gen")
    assert_equal(true, task.needed?)
  end

  def test_out_of_date_predicate
    stamps["src"] = 200
    file("src")
    task = file("out" => "src")
    assert_equal(true, task.out_of_date?(100))
    assert_equal(false, task.out_of_date?(200))
    assert_equal(false, task.out_of_date?(300))
  end

  def test_invoke_skips_up_to_date_file
    stamps["out"] = 200
    stamps["src"] = 100
    file("src") { @log << "src" }
    file("out" => "src") { @log << "out" }
    @app.invoke("out")
    assert_equal([], @log)
  end

  def test_invoke_builds_missing_chain
    file("src") { @log << "src" }
    file("out" => "src") { @log << "out" }
    @app.invoke("out")
    assert_equal(["src", "out"], @log)
  end

  def test_stamps_follow_the_arguments
    stamps["src@a"] = 100
    stamps["out@a"] = 200
    stamps["src@b"] = 300
    stamps["out@b"] = 200
    file("src", [:item_id]) { |t, args| @log << "src #{args[:item_id]}" }
    file("out", [:item_id] => "src") { |t, args| @log << "out #{args[:item_id]}" }
    assert_equal(false, @app.lookup("out").needed?(Picorake::TaskArguments.new([:item_id], ["a"])))
    assert_equal(true, @app.lookup("out").needed?(Picorake::TaskArguments.new([:item_id], ["b"])))
    @app.invoke("out", item_id: "b")
    assert_equal(["out b"], @log)
  end

  def test_an_existing_file_without_a_task_becomes_a_file_task_like_rake
    Picorake.file_stamper = Proc.new { |name| name == "src.txt" ? 200 : nil }
    stamps["out"] = 100
    task = file("out" => "src.txt") { @log << "out" }
    assert_equal(true, task.needed?)
    @app.invoke("out")
    assert_equal(["out"], @log)
    assert_equal(true, @app.lookup("src.txt").is_a?(Picorake::FileTask))
    error = nil
    begin
      file("other" => "missing.txt")
      @app.invoke("other")
    rescue Picorake::Error => e
      error = e
    end
    assert_equal("Don't know how to build task 'missing.txt'", error.message)
  ensure
    Picorake.file_stamper = nil
  end

  def test_transitive_prerequisite_is_considered
    stamps["out"] = 100
    stamps["mid"] = 50
    stamps["src"] = 200
    file("src")
    file("mid" => "src")
    task = file("out" => "mid")
    assert_equal(true, task.needed?)
  end

  # What the times below a second say of "out" and its prerequisites, all of second 100
  def needed_with(times)
    asked = []
    names = times.keys - ["out"]
    times.keys.each { |name| stamps[name] = 100 }
    names.each { |name| file(name) }
    task = file("out" => names)
    Picorake.fine_stamper = Proc.new { |list| asked << list; list.map { |name| times[name] } }
    [task.needed?, asked]
  ensure
    Picorake.fine_stamper = nil
  end

  def test_files_of_the_same_second_are_compared_in_microseconds
    asked = [["out", "a", "b"]]
    assert_equal([true, asked], needed_with("out" => 100_000_001, "a" => 100_000_000, "b" => 100_000_002))
    @app = Picorake::Application.new
    assert_equal([false, asked], needed_with("out" => 100_000_002, "a" => 100_000_000, "b" => 100_000_001))
    @app = Picorake::Application.new
    assert_equal([false, asked], needed_with("out" => 100_000_001, "a" => 100_000_001, "b" => 100_000_001))
  end

  def test_a_time_that_is_not_of_the_same_second_or_not_known_decides_nothing
    assert_equal(false, needed_with("out" => 100_000_001, "a" => 101_000_000, "b" => nil)[0])
    @app = Picorake::Application.new
    assert_equal(false, needed_with("out" => 99_000_000, "a" => 100_000_001)[0])
    @app = Picorake::Application.new
    assert_equal(false, needed_with("out" => nil, "a" => 100_000_001)[0])
  end

  def test_files_are_equal_when_the_fine_stamper_knows_nothing
    stamps["out"] = 100
    stamps["src"] = 100
    file("src")
    task = file("out" => "src")
    assert_equal(false, task.needed?)
    Picorake.fine_stamper = Proc.new { |_names| nil }
    assert_equal(false, task.needed?)
  ensure
    Picorake.fine_stamper = nil
  end

  def test_the_fine_stamper_is_asked_only_when_the_seconds_decide_nothing
    asked = 0
    Picorake.fine_stamper = Proc.new { |_names| asked += 1; nil }
    stamps["out"] = 100
    stamps["same"] = 100
    stamps["old"] = 99
    stamps["new"] = 101
    %w[same old new].each { |name| file(name) }
    assert_equal(false, file("out" => "old").needed?)
    assert_equal(true, file("out" => ["same", "new"]).needed?)
    assert_equal(0, asked)
  ensure
    Picorake.fine_stamper = nil
  end

  def test_a_stamp_may_have_a_fraction
    stamps["out"] = 100.25
    stamps["old"] = 100
    stamps["new"] = 100.5
    %w[old new].each { |name| file(name) }
    task = file("out" => "old")
    assert_equal(false, task.needed?)
    assert_equal(true, file("out" => "new").needed?)
  end

  def test_a_file_made_in_this_second_is_older_than_a_plain_task
    stamps["out"] = Time.now.to_i
    @app.define_task(Picorake::Task, "gen")
    assert_equal(true, file("out" => "gen").needed?)
  end
end
