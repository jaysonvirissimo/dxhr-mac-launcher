# Prints one function of the game from a saved disassembly, with import names.
# Needs dis.txt (objdump -d --no-show-raw-insn <game binary>) and stubs.txt
# (otool -Iv <game binary>) in the same folder as this script.
# usage: fn.rb addr [maxlines]  -- print one function, annotated with import names
T = File.dirname(__FILE__)
stubs = {}
File.foreach("#{T}/stubs.txt") { |l| m = l.match(/^0x([0-9a-f]+)\s+\d+\s+(\S+)/); stubs[m[1].to_i(16)] = m[2] if m }
addr = ARGV[0].sub(/^0x/, '')
max = (ARGV[1] || 150).to_i
on = false; n = 0
File.foreach("#{T}/dis.txt") do |l|
  on = true if !on && l =~ /^\s*#{addr}:/
  next unless on
  m = l.match(/(calll|jmp)\s+0x([0-9a-f]+)/)
  puts l.chomp + (m && stubs[m[2].to_i(16)] ? "   ; #{stubs[m[2].to_i(16)]}" : "")
  n += 1
  break if n >= max || (n > 3 && l =~ /\tretl/ && ARGV[2].nil?)
end
