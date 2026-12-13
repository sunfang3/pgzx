# Run the suite as an unprivileged user with a private copy of a Debian/Ubuntu
# PostgreSQL installation. Never install tests into the system server.
require "fileutils"
require "tmpdir"

def run(*args)
  system(*args, exception: true)
end

major = Integer(ARGV.fetch(0))
source = File.expand_path(ENV.fetch("PG_PREFIX", "/usr"))
Dir.mktmpdir("pgzx") do |root|
  %W[lib/postgresql/#{major} share/postgresql/#{major}].each do |path|
    FileUtils.mkdir_p(File.dirname("#{root}/#{path}"))
    FileUtils.cp_r("#{source}/#{path}", "#{root}/#{path}")
  end
  FileUtils.ln_s("#{source}/include", "#{root}/include")
  FileUtils.ln_s("#{source}/lib/x86_64-linux-gnu", "#{root}/lib/x86_64-linux-gnu")
  bin = "#{root}/lib/postgresql/#{major}/bin"
  ENV["PG_CONFIG"] = "#{bin}/pg_config"
  ENV["PATH"] = "#{bin}:#{ENV.fetch("PATH")}"
  ENV["PGHOST"] = root
  ENV["PGDATA"] = "#{root}/data"
  build = ["zig", "build", "-Dpg-install-root=#{root}", "-p", root]
  run("initdb", "--no-locale", "-E", "UTF8", "-U", "postgres", "-A", "trust")
  run("pg_ctl", "-l", "#{root}/server.log", "-o", "-k #{root} -c listen_addresses='' -c jit=off", "start")
  begin
    run(*build, "unit")
    run(*build, "panic-test")
    Dir.chdir("extensions/pg_simple") { run(*build, "pg_regress") }
    {
      "char_count_zig" => %w[unit pg_regress],
      "pgaudit_zig" => %w[unit],
      "pghostname_zig" => %w[unit pg_regress],
      "sort_support" => %w[pg_regress],
      "spi_sql" => %w[pg_regress],
      "sqlfns" => %w[pg_regress]
    }.each do |name, steps|
      Dir.chdir("examples/#{name}") do
        puts "Testing #{name}"
        run(*build)
        steps.each { |step| run(*build, step) }
      end
    end
  ensure
    run("pg_ctl", "stop")
  end
end
