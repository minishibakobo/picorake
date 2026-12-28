# picorake

Rakefiles without CRuby. picorake is `rake` for PicoRuby: write tasks the way you know, and run them wherever PicoRuby runs.

```ruby
desc "Copy the source"
task default: "build/app.txt"

file "build/app.txt" => "src/app.txt" do |t|
  sh "mkdir", "-p", "build"
  sh "cp", "src/app.txt", t.name
end
```

```console
$ picorake
mkdir -p build
cp src/app.txt build/app.txt
$ picorake        # nothing is newer, so nothing runs
```

- **Nothing to build.** With PicoRuby 4.1.0 or later installed, `exe/picorake` runs as it is. The Rakefile is read at run time.
- **The same meaning as rake.** Prerequisites, `file` timestamps, namespaces, task arguments, the search in parent directories and `rakelib/*.rake` follow rake. Some of rake is left out, such as `multitask` and `rule`; see [Writing a Rakefile](#writing-a-rakefile).
- **Small enough for a microcontroller.** The core is plain Ruby for both mruby and mruby/c. Its tests also pass on PicoRuby.wasm and on an ESP32-S3 in QEMU. `sh` needs a POSIX host.
- **A library too.** An app can define tasks and run them one step at a time, for example from a job queue.

In a project made with [`pico`](https://github.com/minishibakobo/picoruby-selfhost), `pico rake` runs the version of picorake that the project has locked. `pico` is for what every project does, such as `pico test`; the Rakefile is for what only your project does, like the `rails` command and `rake`.

| Part | Contents | Runs on |
| --- | --- | --- |
| `mrbgems/picorake` | The core: DSL, tasks, prerequisite resolution, `plan` | mruby (picoruby), mruby/c (femtoruby) |
| `mrbgems/picorake-cli` | `Picorake::CLI`, the command line that `picorake` runs | mruby (picoruby), mruby/c (femtoruby) |
| `mrbgems/picorake-stdlib` | What Rakefiles use of CRuby's standard library and of rake's own API: `FileUtils`, `Open3`, `Rake::TestTask` and others | mruby on a POSIX host |
| `mrbgems/picorake-spawn` | `Picorake::Spawn`, which starts external commands from an argv without a shell | mruby on a POSIX host |
| `exe/picorake` | The `picorake` command and `sh`, with no VM to build | An installed PicoRuby 4.1.0 or later |
| `mrbgems/picorake-bin` | The `picorake` command and `sh`, with the gems above | mruby on a POSIX host |
| `bin/r2p2-files` | Writes `/bin/picorake` for the R2P2 shell | R2P2-ESP32 on mruby |

## Writing a Rakefile

Write it as you would for rake.

```ruby
desc "Build build/app.txt"
task default: "build/app.txt"

file "build/app.txt" => ["src/app.txt"] do |t|
  sh "mkdir", "-p", "build"
  sh "cp", "src/app.txt", t.name
end

namespace :deploy do
  desc "Push to the given target"
  task :push, [:target] => "build/app.txt" do |t, args|
    puts "push to #{args[:target] || ENV['TARGET']}"
  end
end
```

- Supported: `task`, `file`, `namespace`, `desc`, `task default:`, tasks with arguments (`task :name, [:arg] => [:dep]`), `enhance`, `sh`, `ENV`, `require`
- Prerequisites run first, depth first, and each task runs at most once per run. A circular dependency stops the run with `Picorake::Error`
- An argument is passed to a prerequisite only when the prerequisite declares an argument with the same name
- A `file` task runs when its file is missing or when any prerequisite is newer than it, down to the microsecond (see [File times](#file-times)). A prerequisite with no task is treated as an empty `file` task when its file exists
- Inside a `namespace`, prerequisites are looked up from the inner scope outward. `^` starts the lookup one scope out, and `rake:` starts it at the top level
- Load other Ruby files with `require_relative`, or with an absolute path, such as `require "#{Dir.pwd}/lib/helper"`
- Files matching `rakelib/*.rake` next to the Rakefile are read after it, in name order. A Rakefile that also loads them itself defines their actions twice, as in rake
- `exit` and `abort` in a task end the run with their status, as in rake
- Not supported: `multitask` and `-j`, `rule`, `import`

### File times

Timestamps are compared as Integers in epoch microseconds. `File::Stat` of PicoRuby 4.1.0 gives the time of a file in seconds, so on a POSIX host picorake asks the `stat` command for the rest, only when a file and a prerequisite are of the same second and no other prerequisite is newer. That takes a few milliseconds for each such `file` task.

Files of the same second count as equally old, so that nothing runs, where there is no `stat` of GNU or BSD, on R2P2 and on PicoRuby.wasm. A plain `task` as a prerequisite is newer than any file made before it, everywhere.

### Rakefiles written for rake

On a POSIX host, picorake also has what Rakefiles commonly take from rake and from CRuby's standard library, so many Rakefiles written for rake run unchanged. `test/rake` holds Rakefiles that must do the same under CRuby's rake and under picorake.

| From | What is there |
| --- | --- |
| rake | `Rake::Task[name]` with `invoke`, `reenable` and `enhance`, `Rake::Task.task_defined?`, `directory`, `ruby`, `mkdir_p`, `touch`, `cp`, `cp_r`, `ln_s`, `ln_sf`, `rm_r`, `rm_f`, `rm_rf`, `cd`, `sh` with a Hash of environment variables first |
| `rake/testtask` | `Rake::TestTask` with `libs`, `test_files`, `pattern`, `warning`, `verbose`, `ruby_opts`, `options`, `description`, `deps`, and `TEST=` and `TESTOPTS=` |
| `rake/clean` | `CLEAN`, `CLOBBER` and their tasks |
| `FileList` | `FileList[pattern, ...]`, `include`, and what `Enumerable` has |
| `fileutils` | `FileUtils.mkdir_p`, `touch`, `cp`, `cp_r`, `ln_s`, `ln_sf`, `rm_r`, `rm_f`, `rm_rf`, `remove_entry`, `cd`, with `verbose:` |
| `open3` | `capture2`, `capture2e`, `capture3` |
| `tmpdir`, `shellwords`, `timeout` | `Dir.mktmpdir`, `Dir.tmpdir`; `Shellwords.split`, `escape`, `join`, `String#shellescape`, `Array#shelljoin`; `Timeout.timeout` |
| Core | `abort`, `chdir:` for `system` and `spawn`, an Array for `IO.popen`, an environment for `exec`, `File.foreach` without a block |

`json`, `digest`, `yaml`, `etc`, `Struct`, `Thread` and the like come from the PicoRuby that runs picorake. An installed PicoRuby 4.1.0 has them; the built command has only the gems of its build config.

`RbConfig.ruby`, `RbConfig::CONFIG["bindir"]`, `FileUtils::RUBY` and `Rake::TestTask` name the first `ruby` on `PATH` that is not PicoRuby, or the one that it starts when it is a shim of rbenv or mise, because Rakefiles use them to run what needs CRuby, such as minitest. When there is none, they name what PicoRuby gives. `RUBY_PLATFORM` is in lower case, as in CRuby.

What is left out can be written another way, which rake runs too:

| Instead of | Write |
| --- | --- |
| `sh "cd dir && make"` | `sh "make", chdir: "dir"` |
| `sh "git clone #{url} #{dir}"` | `sh "git", "clone", url, dir` |
| `sh "a \| b > c"`, and any other shell syntax | `sh "sh", "-c", "a \| b > c"` |
| `sh(...) { \|ok, status\| ... }`, `sh ..., verbose: false` | `ok = system(...)` |
| `FileUtils.mv`, `install` | `sh "mv", from, to` |
| `list.exclude(...)`, `list.ext(...)`, `pathmap` | `list.reject { ... }`, `list.map { ... }` |
| `rule ".o" => ".c"` | `Dir["*.c"].each { \|c\| file(c.sub(/c$/, "o") => c) { ... } }` |
| `import "x.rake"` | Put it in `rakelib/`, or `require_relative` it |
| `multitask a: [:b, :c]` | `task a: [:b, :c]` |
| `Open3.capture2(..., stdin_data: text)` | `IO.popen([...], "r+") { \|io\| io.write(text); io.close_write; io.read }` |
| `spawn(..., pgroup: true)` | No replacement. Run that task with CRuby's rake |
| `require "bundler/setup"`, gems | Start CRuby: `sh "bundle", "exec", "ruby", "script.rb"` |

A `sh` in picorake gives the command an empty stdin, so start an interactive command with `system`.

## The picorake command

```text
picorake [-f FILE] [-T] [-n] [NAME=VALUE ...] [TASK[ARG,...] ...]
picorake -V
```

| Argument | Effect |
| --- | --- |
| none | Reads the Rakefile and runs `default` |
| `-V` | Prints the picorake commit and the PicoRuby commit the command was built from |
| `-f FILE` | Reads `FILE` instead of `rakefile`, `Rakefile`, `rakefile.rb` or `Rakefile.rb` |
| `-T` | Lists the tasks that have a `desc` |
| `-n` | Prints the order tasks would run in, without running them |
| `NAME=VALUE` | Sets `ENV["NAME"]` to `VALUE` for the run |
| `TASK[ARG,...]` | Runs the task with arguments. Quote it in zsh |

The Rakefile is looked up in the current directory, then in each parent. When it is found in a parent, picorake moves there, prints `(in DIRECTORY)` to stderr, and runs the tasks there.

When the Rakefile is missing or a task fails, picorake prints `picorake aborted!` and the reason to stderr and exits with status 1.

```console
$ picorake -T
picorake default              # Build build/app.txt
picorake deploy:push[target]  # Push to the given target
$ picorake "deploy:push[stg]"
mkdir -p build
cp src/app.txt build/app.txt
push to stg
$ picorake TARGET=prod deploy:push
push to prod
```

### Installing

With PicoRuby 4.1.0 or later installed, such as by `rbenv install picoruby-4.1.0`, clone picorake and link `exe/picorake` into a directory on your `PATH`. There is nothing to build, and running it needs no CRuby.

```console
$ git clone https://github.com/minishibakobo/picorake.git
$ ln -s "$PWD/picorake/exe/picorake" ~/.local/bin/picorake
```

It runs `picoruby` from `PATH`, or the one named by `PICORUBY`. The `timeout_ms:` option of `sh` and `Picorake::Spawn` need `picorake-spawn`, a C extension, so they need the built command below.

### Building

To get a single `picorake` binary with `Picorake::Spawn`, build it. Install git, a C compiler and the CRuby version named by `.ruby-version`, using a version manager that reads `.ruby-version`, such as rbenv.

```console
$ git clone https://github.com/minishibakobo/picorake.git
$ cd picorake
$ bin/picoruby-vm ensure
```

`bin/picoruby-vm ensure` fetches PicoRuby at the commit named by `SHA` in `bin/picoruby-vm` into `vendor/picoruby` and builds it with `build_config/host.rb`. Put the resulting `vendor/picoruby/build/host/bin/picorake` in a directory on your `PATH`.

## Running picorake from the R2P2 shell

picorake runs on R2P2-ESP32 boards that run the mruby VM (ESP32-S3). In your R2P2-ESP32 checkout, add `picorake-cli` to `components/picoruby-esp32/build_config/xtensa-esp-picoruby.rb`.

```ruby
conf.gem gemdir: "/path/to/picorake/mrbgems/picorake-cli"
```

Then, in the R2P2-ESP32 checkout, build and flash the firmware, write `/bin/picorake` with picorake's `bin/r2p2-files`, and send it to the board.

```console
$ rake picoruby:build
$ rake flash
$ /path/to/picorake/bin/r2p2-files out
$ rake "picomodem:put[out/bin/picorake,/bin/picorake]"
```

In the R2P2 shell, run `picorake` in the directory that holds the Rakefile.

```console
$> picorake -T
$> picorake deploy:push[stg]
```

The R2P2 shell has no `sh`. `file` tasks use the file system's modification times. The Rakefile is compiled on the board, and a Rakefile too large for the VM heap stops with `picorake aborted!` and `NoMemoryError`.

## Building picorake into your own VM

The PicoRuby commit and the CRuby version are chosen by your build, not by picorake. To check picorake on your PicoRuby commit, run its tests with `PICORUBY_SHA` (see Development).

Add `picorake-bin` to your PicoRuby build config to get the `picorake` command and `Picorake::Spawn`. It brings `picorake-cli`, `picorake-stdlib`, `picorake-spawn` and `picorake` from the same picorake commit. Name that commit in `checksum_hash`.

```ruby
conf.gem github: "minishibakobo/picorake", path: "mrbgems/picorake-bin", checksum_hash: "<picorake commit>"
```

From a picorake checkout in your project, such as `vendor/picorake`, use `gemdir`.

```ruby
conf.gem gemdir: File.expand_path("../vendor/picorake/mrbgems/picorake-bin", __dir__)
```

Gems of your own added to the same build config can be used from your Rakefile. picorake's `build_config/host.rb` is an example of a complete build config.

## Using picorake as a library in your app

The core gem alone lets an app define and run tasks.

```ruby
app = Picorake.application
Picorake.define_task(Picorake::Task, :build) { |t, args| puts t.name }
Picorake.define_task(Picorake::Task, :default => :build)

app.invoke("default")
app.lookup("build")   # => Picorake::Task
app.plan("default")   # => [task, args] pairs that need to run, in run order
```

| API | Behavior |
| --- | --- |
| `Picorake.application` | The `Picorake::Application` that holds the tasks |
| `Picorake.define_task(klass, *args, &block)` | Defines a task of class `klass`. `*args` takes the same forms as the DSL's `task` |
| `app.load(path)` | Reads a Rakefile. The DSL methods such as `task` are added to `Object` |
| `app.invoke(name, args_hash = {})` | Runs the task after its prerequisites |
| `app.plan(name, args_hash = {})` | Returns the steps that need to run, in run order, without running them |
| `app[name]`, `app.lookup(name)` | Returns the task. When there is none, `[]` raises `Picorake::Error` and `lookup` returns nil |
| `task.needed?(args)`, `task.execute(args)` | Checks and runs a single step |
| `Picorake.file_stamper = callable` | The timestamp source for `file` tasks. `callable.call(name)` returns epoch seconds or nil |
| `Picorake.fine_stamper = callable` | Asked about files of the same second. `callable.call(names)` returns an Array with the epoch microseconds of each file, nil for one it does not know, or nil when it knows none |
| `task.timestamp(args)` | The time that is compared, in epoch microseconds. `Picorake::LATE`, later than any other, when the file is missing |

Running only the first step of `plan` moves the work forward one step at a time.

```ruby
stage, args = app.plan("summary", item_id: id).first
stage.execute(args) if stage
```

A subclass of `FileTask` that overrides `stamp` changes where that task's timestamp comes from. `stamp` returns epoch seconds, as an Integer or a Float, or nil.

```ruby
class RecordTask < Picorake::FileTask
  def stamp(args = nil)
    Store.updated_at(name)
  end
end
Picorake.define_task(RecordTask, "summary")
```

### mruby (picoruby)

Add the core gem to your build config.

```ruby
conf.gem gemdir: File.expand_path("../vendor/picorake/mrbgems/picorake", __dir__)
```

### mruby/c (femtoruby)

Add `picoruby-require` and `picoruby-time` to your build config.

```ruby
conf.gem core: "picoruby-require"
conf.gem core: "picoruby-time"
```

Put the Ruby files from `mrbgems/picorake/mrblib/` in a directory the VM can read, such as `/lib/picorake`, and `require` them in numeric order.

```ruby
root = "/lib/picorake"
%w(00_picorake 10_task_arguments 20_task 30_file_task 40_application 50_dsl).each do |name|
  require "#{root}/#{name}.rb"
end
```

On mruby/c:

- `private` is not enforced, so the DSL methods can be called from outside
- A task action inside a `namespace` block cannot read local variables from outside the `namespace` call. Use instance variables or constants
- There is no `lambda` or `proc`, so pass a `Proc.new` to `file_stamper` and `fine_stamper`
- `Dir.pwd` of PicoRuby 4.1.0 ends the program in a directory whose path is 64 bytes or longer

## sh and Picorake::Spawn

`sh` and `Picorake::Spawn` start external commands without a shell. Commands are looked up on `PATH`. On a VM without `Picorake::Spawn`, `sh` runs on `Kernel#system`, and `timeout_ms:` raises `ArgumentError`.

`sh` takes the command and each argument as separate strings, after an optional Hash of environment variables, where nil removes one. It prints the command line to stderr, runs it, and raises `Picorake::Error` when the exit status is not 0. A single string that contains whitespace raises `ArgumentError`.

```ruby
sh "git", "fetch", "origin"
sh "make", chdir: "firmware", timeout_ms: 60_000
```

Use `Picorake::Spawn` to capture output.

```ruby
output, status = Picorake::Spawn.run(["git", "rev-parse", "HEAD"])
status = Picorake::Spawn.run(["make"], out: :inherit, err: :inherit)
output, statuses = Picorake::Spawn.pipeline([["git", "log", "--oneline"], ["head", "-n", "3"]])
output, status = Picorake::Spawn.run(["cat"], stdin_from: [[["printf", "%s", "a"]], [["date"]]])
```

| Option | Value |
| --- | --- |
| `stdin:` | A string written to the child's stdin. Without it, stdin is `/dev/null` |
| `stdin_from:` | An array of pipelines. Their outputs are joined in order and fed to the child's stdin. Cannot be used with `stdin:` |
| `out:` | `:capture` (default) returns `[output, status]`. `:inherit` writes to the parent's stdout and returns `status` |
| `err:` | `:merge` (default for `run`) goes where stdout goes, `:null` (default for `pipeline`) discards it, `:inherit` uses the parent's stderr |
| `chdir:` | The child's working directory |
| `timeout_ms:` | The children run in a process group of their own. When exceeded, that whole process group is stopped and `Picorake::Spawn::TimeoutError` is raised. Without `timeout_ms:`, the children stay in the caller's process group, so a Ctrl-C at the terminal reaches them too |

A command that cannot be started raises `Picorake::Spawn::Error`. When a `stdin_from:` pipeline fails, the child is not started and `Picorake::Spawn::FeedError` is raised. `FeedError` has `index` (which pipeline), `stage` (which stage in it) and `status`. `stage` is the first stage that exited non-zero, skipping stages killed by SIGPIPE (status 141), which die because a later stage stopped reading. When every failed stage was killed by SIGPIPE, `stage` is the first of them.

## Development

```console
$ bin/test
```

`bin/test` starts with `bin/static`, which runs RuboCop's Lint on the code for CRuby and compiles the code for PicoRuby with its `mrbc`. RuboCop comes from the `Gemfile`; picorake itself needs no gem. Then it builds the VMs when they are not of the present sources, then runs `test/core` and `test/cli` on both the mruby and mruby/c VMs and `test/host` on the mruby VM. `test/host/rake_cli_test.rb` runs the Rakefiles of `test/rake` under the `rake` on `PATH` and under picorake, and compares the output, the exit status and the files.

The test files run side by side, and each output is printed whole. `PICOTEST_FILTER=<part of a file name>` runs only the files it names. `bin/picoruby-vm` builds again when the content of a source, the PicoRuby commit, the build config, the compiler, its settings or the CRuby version differs, not when only a time does. Install [ccache](https://ccache.dev) to build in seconds after the first time.

To run the command-line tests on `exe/picorake` too, name an installed PicoRuby that has no picorake gems in `STOCK_PICORUBY`.

```console
$ STOCK_PICORUBY="$(rbenv prefix picoruby-4.1.0)/bin/picoruby" bin/test
```

To see that what worked before still works, run the tests of an earlier commit (`origin/main` by default) on the current code after `bin/test`.

```console
$ bin/compat <commit>
```

`git config core.hooksPath .githooks` runs both before a push that changes code or tests, and stops the push when either fails. Claude Code enables it by itself.

To run the tests on another PicoRuby commit, such as the one your own VM is built from, name it in `PICORUBY_SHA`. The VMs are built from that commit instead of the one named by `SHA` in `bin/picoruby-vm`.

```console
$ PICORUBY_SHA=<commit> bin/test
```

## License

MIT
