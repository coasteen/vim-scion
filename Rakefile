#PLEASE DO NOT MESS WITH THIS FILE
#PLEASE DO NOT MESS WITH THIS FILE
#PLEASE DO NOT MESS WITH THIS FILE
#PLEASE DO NOT MESS WITH THIS FILE
require 'rake'

task :default do
  args = ARGV[1..-1] || []
  system("ruby scion.rb #{args.join(' ')}")
  exit(0)
end

task :install do
  system("ruby scion.rb")
  exit(0)
end

task :list do
  system("ruby scion.rb --list")
  exit(0)
end

task :status do
  system("ruby scion.rb --status")
  exit(0)
end

task :clean do
  system("ruby scion.rb --clean")
  exit(0)
end

task :freeze do
  system("ruby scion.rb --freeze")
  exit(0)
end

task :restore do
  system("ruby scion.rb --restore")
  exit(0)
end
