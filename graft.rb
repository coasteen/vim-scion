#!/usr/bin/env ruby

require("./config.rb")
require("fileutils")

PL = CONFIG[:plugins]
RT = File.expand_path("#{CONFIG[:runtime]}/pack/graft/start")

# Create pack directory
if !Dir.exist?(RT)
  FileUtils.mkdir_p(RT)
end

# Install plugins
PL.each do |plugin|
  # Dynamic plugin link
  link = plugin.include?("://") ? plugin : "https://github.com/#{plugin}"
  
  # Base name of plugin
  name = File.basename(link, ".git")

  # Handle plugin already exists
  if Dir.exist?("#{RT}/#{name}")
    puts "Skipping #{name} (already installed)"
    next
  end
  
  # install plugin
  if system("git clone #{link} #{RT}/#{name}")
    puts("Done: install plugin #{link}")
  else
    puts("Fatal: failed to install plugin #{link}")
  end
end
