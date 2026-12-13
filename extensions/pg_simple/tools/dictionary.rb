# Regenerate from wangfenjin/simple at the revision recorded in NOTICE.
# Usage: ruby tools/dictionary.rb /path/to/simple
source = File.expand_path(ARGV.fetch(0))
Dir.chdir(File.expand_path("../src", __dir__))
rows = {}
File.foreach("#{source}/contrib/pinyin.txt", encoding: "UTF-8") do |line|
  next if line.start_with?("#")
  code, readings = line.strip.split(": ")
  words = readings.unicode_normalize(:nfd).gsub(/\p{Mn}/, "").split(",")
  abort line unless words.all? { |w| w.match?(/\A[a-z]+\z/) }
  rows[Integer(code.delete_prefix("U+"), 16)] = words.flat_map { |w| [w, w[0]] }.uniq.sort.join(" ")
end

# Fixed-size sorted (code point, offset) pairs and NUL-terminated ASCII lists.
index = [rows.size].pack("V")
data = +"".b
rows.sort.each do |code, words|
  index << [code, data.bytesize].pack("VV")
  data << words << "\0"
end
File.binwrite("readings.bin", index + data)

header = File.read("#{source}/src/pinyin.h").gsub(%r{//.*}, "")
%w[valid prefix].each do |name|
  words = header[/pinyin_#{name} = \{(.*?)\};/m, 1].scan(/"([a-z]+)"/).flatten
  File.write("#{name}.txt", words.uniq.sort.join("\n") + "\n")
end
