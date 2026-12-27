MRuby::Gem::Specification.new('picorake-stdlib') do |spec|
  spec.license = 'MIT'
  spec.author  = 'bash0C7'
  spec.summary = "What Rakefiles use of CRuby's standard library and of rake, for a POSIX host"

  mruby_gems = "#{MRUBY_ROOT}/mrbgems/picoruby-mruby/lib/mruby/mrbgems"
  %w[mruby-io mruby-dir mruby-array-ext mruby-enumerator mruby-enum-ext mruby-errno mruby-exit mruby-fiber
     mruby-kernel-ext
     mruby-signal mruby-string-ext mruby-struct mruby-process
     mruby-process-spawn mruby-task mruby-task-thread].each do |name|
    spec.add_dependency name, gemdir: "#{mruby_gems}/#{name}"
  end
  spec.add_dependency 'picoruby-env'
  spec.add_dependency 'picoruby-require'
  spec.add_dependency 'picorake', gemdir: "#{dir}/../picorake"
end
