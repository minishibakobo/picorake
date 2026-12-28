module Picorake
  def self.file_stamper
    STATE[:file_stamper]
  end

  def self.file_stamper=(callable)
    STATE[:file_stamper] = callable
  end

  # For files of the same second, on a VM whose file times end at the second.
  # callable.call(names) returns an Array with the epoch microseconds of each file,
  # nil for one that is not known, or nil when none is
  def self.fine_stamper
    STATE[:fine_stamper]
  end

  def self.fine_stamper=(callable)
    STATE[:fine_stamper] = callable
  end

  class FileTask < Task
    def self.scope_name(scope, task_name)
      task_name.to_s
    end

    # in epoch seconds, nil when the file is missing
    def stamp(args = nil)
      source = Picorake.file_stamper
      source && source.call(name)
    end

    def timestamp(args = nil)
      seconds = stamp(args)
      seconds ? seconds * 1_000_000 : LATE
    end

    def needed?(args = nil)
      current = stamp(args)
      current.nil? || out_of_date?(current, args)
    end

    # current is what stamp returned
    def out_of_date?(current, args = nil)
      current *= 1_000_000
      same = []
      newer = all_prerequisite_tasks.any? do |pre|
        time = pre.timestamp(args ? args.new_scope(pre.arg_names) : nil)
        same << pre.name if time == current && pre.is_a?(FileTask)
        time > current
      end
      newer || (!same.empty? && newer_within_the_second?(same, current))
    end

    private

    # A time of another second is not of what stamp told of, and decides nothing
    def newer_within_the_second?(names, second)
      source = Picorake.fine_stamper
      own, *others = source && source.call([name] + names)
      return false unless own && own / 1_000_000 * 1_000_000 == second
      others.any? { |time| time && time > own && time / 1_000_000 * 1_000_000 == second }
    end
  end
end
