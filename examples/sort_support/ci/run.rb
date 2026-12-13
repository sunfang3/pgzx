#!/usr/bin/env ruby
# The repository CI entry point invokes ./ci/run.sh in each example.
args = ["zig", "build", "-p", ENV.fetch("PG_HOME")]
args << "pg_regress" unless ARGV.first == "build"
exec(*args)
