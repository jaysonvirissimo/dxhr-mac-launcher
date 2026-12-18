# Reads a frame log from tools/log-frame-times.rb (MAC32_FRAMELOG) and prints the measures
# dxhrfix uses and those of PipeKnight's game catalogue (1% low, p95, p99, frames over
# 16.7 and 33.3 ms), so the numbers can be compared.
#
#   frame-stats.rb [--from S] [--to S] [--skip S] [--csv LABEL] log
#       Frames from S seconds to S seconds after the log starts (default: all), with the
#       first --skip seconds of that window left out (default 0). Prints frames, minutes,
#       median, mean fps, 1% low fps (1000 / the mean of the slowest 1% of frames, as in
#       PipeKnight's catalogue), p95 and p99, frames over 16.7 and 33.3 ms, frames over
#       50 ms per minute, frames over 100 ms, worst frame,
#       compiles and links, the share of slow frames (over 50 ms) with a compile or link in
#       them, the host-call share of the thread that presents most frames, and the
#       frames per presenting thread. --csv prints one CSV row instead.
#   frame-stats.rb --slow [--from S] [--to S] log
#       Lists each frame over 50 ms with its compiles, links, host time and slowest host call.
#   frame-stats.rb --prof [--from S] [--to S] prof
#       From a MAC32_HOSTPROF file: the difference between the snapshots nearest to the two
#       times, as host time per frame by function (top 25), and the whole host time per frame.
args = ARGV.dup
opt = ->(name) { i = args.index(name) and (args.delete_at(i); args.delete_at(i).to_f) }
from = opt.("--from") || 0.0
to = opt.("--to") || Float::INFINITY
skip = opt.("--skip") || 0.0
csv = (i = args.index("--csv")) && (args.delete_at(i); args.delete_at(i))
slow = args.delete("--slow")
prof = args.delete("--prof")
file = args.first or abort "usage: see the header of #{__FILE__}"

if prof
  snaps = []
  File.foreach(file) do |l|
    if l =~ /^# frame (\d+) t_ms ([\d.]+)/ then snaps << { frame: $1.to_i, t: $2.to_f / 1000, rows: {} }
    elsif snaps.any? && l =~ /^(\d+) ([\d.]+) (\S+)/ then snaps.last[:rows][$3] = [$1.to_i, $2.to_f]
    end
  end
  abort "no snapshots" if snaps.size < 2
  a = snaps.min_by { |s| (s[:t] - from).abs }
  b = snaps.min_by { |s| (s[:t] - [to, snaps.last[:t]].min).abs }
  abort "the window holds less than two snapshots" if b[:frame] <= a[:frame]
  frames = b[:frame] - a[:frame]
  secs = b[:t] - a[:t]
  d = b[:rows].map { |n, (c, ms)| c0, ms0 = a[:rows][n] || [0, 0.0]; [n, (c - c0) / frames.to_f, (ms - ms0) / frames] }
  printf("snapshots %.1f s to %.1f s: %d frames, %.1f ms per frame\n", a[:t], b[:t], frames, secs * 1000 / frames)
  printf("%10s %10s  %s\n", "calls/fr", "ms/fr", "host function (inclusive, all threads)")
  d.sort_by { |_, _, ms| -ms }.first(25).each { |n, c, ms| printf("%10.1f %10.3f  %s\n", c, ms, n) }
  printf("%10.1f %10.3f  all host functions (sum, nested calls counted twice)\n", d.sum { _2 }, d.sum { _3 })
  exit
end

rows = File.foreach(file).map { |l| t = l.split; t.first(9).map(&:to_f) + [t[9]] }.select { |r| r.compact.size >= 6 }
abort "empty log" if rows.empty?
t0 = rows.first[0] / 1000
rows = rows.select { |r| s = r[0] / 1000 - t0; s >= from + skip && s <= to }
abort "no frames in the window" if rows.empty?
# columns: t_ms frame_ms compiles links host_ms calls [thread thread_ms]
# host_share: host time of the thread that presents most frames over its own frame time.
by_thr = rows.group_by { _1[6] || 1 }
main = by_thr.max_by { _2.size }[1]
own = main.select { (_1[7] || _1[1]) > 0 }
host_share = (own.sum { _1[4] } / own.sum { _1[7] || _1[1] }).round(3)
presenters = by_thr.map { |t, r| "t#{t.to_i}:#{r.size}" }.join(" ")

if slow
  puts "   time_s  frame_ms  compiles  links  host_ms  slowest host call"
  rows.select { |r| r[1] > 50 }.each { |r| printf("%9.2f %9.1f %9d %6d %8.1f  %s\n", r[0] / 1000 - t0, r[1], r[2], r[3], r[4], r[9] ? format("%.1f ms %s", r[8], r[9]) : "-") }
  exit
end

ft = rows.map { _1[1] }.sort
minutes = ft.sum / 60_000.0
pct = ->(p) { ft[[(ft.size * p).ceil - 1, 0].max] }
over50 = rows.select { _1[1] > 50 }
with_compile = over50.count { _1[2] + _1[3] > 0 }
st = {
  frames: ft.size,
  minutes: minutes.round(2),
  median_ms: pct.(0.5).round(1),
  fps_mean: (ft.size / (ft.sum / 1000)).round(1),
  fps_1pct_low: (1000 / (w = ft.last([(ft.size / 100.0).ceil, 1].max)).sum * w.size).round(1),
  p95_ms: pct.(0.95).round(1),
  p99_ms: pct.(0.99).round(1),
  over16_7: ft.count { _1 > 1000 / 60.0 },
  over33_3: ft.count { _1 > 1000 / 30.0 },
  over50_per_min: (over50.size / minutes).round(1),
  over100: ft.count { _1 > 100 },
  worst_ms: ft.last.round(1),
  compiles: rows.sum { _1[2] }.to_i,
  links: rows.sum { _1[3] }.to_i,
  slow_with_compile: over50.empty? ? "-" : "#{with_compile}/#{over50.size}",
  host_share: host_share,
  host_calls_per_frame: (rows.sum { _1[5] } / ft.size).round,
}
if csv
  puts (["run"] + st.keys).join(",") if ENV["HEADER"]
  puts ([csv] + st.values).join(",")
else
  st.each { |k, v| printf("%-22s %s\n", k, v) }
  printf("%-22s %s\n", "presenters", presenters)
end
