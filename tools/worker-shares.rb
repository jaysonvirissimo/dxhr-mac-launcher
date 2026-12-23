# What OpenGL's worker threads do, from a recording of tools/sample-guest.c.
# usage: worker-shares.rb <samples.txt> [...]
# The workers are the threads that were seen running under _pthread_wqthread. "active" is the share of all
# sampling moments in which at least one of them ran. The other shares are of the workers' running samples;
# they overlap, since one stack can have several of the names.
NAMES = { "gleCmdProcessor" => /`gleCmdProcessor\+/, "draw calls" => /DrawElements|DrawArrays|DrawRangeElements/,
          "glBlitFramebuffer" => /BlitFramebuffer/, "local parameters" => /ProgramLocalParameter/, "environment parameters" => /ProgramEnvParameter/,
          "texture uploads" => /TexSubImage/, "buffer data and maps" => /BufferData|BufferSubData|MapBuffer/ }
ARGV.each do |path|
  sym = {}; samples = []; cpu = {}; ms = ticks = 0; whole = false
  File.foreach(path, encoding: "BINARY") do |l|
    f = l.split
    case f[0]
    when "#" then f[1] == "ms" ? (ms = f[2].to_f; ticks = f[4].to_i) : whole = f[1] == "end"
    when "T" then cpu[f[1].to_i] = f[3].to_f
    when "A" then sym[f[1]] = f[2]
    when "S" then samples << [f[1], f[2].to_i, f[4..]] if f[3] == "1"
    end
  end
  abort "#{path}: not a whole recording" unless whole && ticks > 0
  has = ->(stack, re) { stack.any? { |pc| sym[pc]&.match?(re) } }
  ids = samples.select { |_, _, st| has.(st, /`_pthread_wqthread\+/) }.map { |x| x[1] }.uniq
  w = samples.select { |x| ids.include?(x[1]) }
  abort "#{path}: no worker thread seen running" if w.empty?
  puts "#{path}: #{ids.size} worker threads, #{w.size} running samples in #{ticks} moments (%.1f s)" % (ms / 1000)
  puts "  %-24s %5.1f%%" % ["active", 100.0 * w.map(&:first).uniq.size / ticks]
  puts "  %-24s %5.1f%% of one processor" % ["processor use", 100_000 * cpu.values_at(*ids).sum / ms]
  puts "  %-24s %5.1f%%" % ["no readable stack", 100.0 * w.count { |x| x[2].none? { |pc| sym[pc] } } / w.size]
  NAMES.each { |k, re| puts "  %-24s %5.1f%%" % [k, 100.0 * w.count { |x| has.(x[2], re) } / w.size] }
end
