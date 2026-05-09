#!/usr/bin/env ruby

require("./config.rb")
require("fileutils")
require("optparse")
require("json")
require("thread")

class PluginManager
  attr_reader :plugins_dir, :plugins_list

  def initialize(config)
    @plugins_list = CONFIG[:plugins]
    @runtime_path = File.expand_path(CONFIG[:runtime])
    @plugins_dir = File.expand_path("#{@runtime_path}/pack/scion/start")
    @opt_dir = File.expand_path("#{@runtime_path}/pack/scion/opt")
    @state_file = File.expand_path("#{@runtime_path}/scion_state.json")
    ensure_directories_exist
    load_state
  end

  def self.run
    options = parse_cli_options
    manager = new(CONFIG)

    case options[:command]
    when :list
      manager.list_plugins(options[:all])
    when :status
      manager.show_status
    when :freeze
      manager.create_freeze_file
    when :restore
      manager.restore_from_freeze
    else
      manager.sync_plugins(options[:dry_run])
    end
  end

  def self.parse_cli_options
    options = { command: :sync, dry_run: false, all: false }

    OptionParser.new do |opts|
      opts.banner = "usage: #{$0} [options]"
      opts.separator ""
      opts.separator "commands:"

      opts.on("-l", "--list", "list installed plugins") do
        options[:command] = :list
      end

      opts.on("-s", "--status", "show plugin status") do
        options[:command] = :status
      end

      opts.on("-f", "--freeze", "create a freeze file with current versions") do
        options[:command] = :freeze
      end

      opts.on("-r", "--restore", "restore versions from freeze file") do
        options[:command] = :restore
      end

      opts.on("--dry-run", "show what would be done without doing it") do
        options[:dry_run] = true
      end

      opts.on("-a", "--all", "show all plugins including commit hashes") do
        options[:all] = true
      end

      opts.on("-h", "--help", "show this help message") do
        puts opts
        exit
      end
    end.parse!

    options
  end

  def sync_plugins(dry_run = false)
    wanted_names = @plugins_list.map { |p| plugin_name_from_url(p) }
    installed_names = Dir.children(@plugins_dir)
    
    to_install = @plugins_list.reject { |p| installed_names.include?(plugin_name_from_url(p)) }
    to_update = installed_names.select do |name|
      Dir.exist?("#{@plugins_dir}/#{name}") && File.exist?("#{@plugins_dir}/#{name}/.git")
    end
    to_uninstall = installed_names.reject { |name| wanted_names.include?(name) }

    if dry_run
      puts "dry run - would do the following:"
      puts "  install: #{to_install.map { |p| plugin_name_from_url(p) }.join(', ')}" if to_install.any?
      puts "  update: #{to_update.join(', ')}" if to_update.any?
      puts "  uninstall: #{to_uninstall.join(', ')}" if to_uninstall.any?
      if to_install.empty? && to_update.empty? && to_uninstall.empty?
        puts "  nothing to do"
      end
      return
    end

    if to_uninstall.any?
      puts "uninstalling #{to_uninstall.size} plugin(s)..."
      to_uninstall.each do |name|
        target_dir = "#{@plugins_dir}/#{name}"
        if Dir.exist?(target_dir)
          FileUtils.rm_rf(target_dir)
          puts "  removed #{name}"
          @state["installed"].delete(name)
        end
      end
    end

    if to_install.any?
      puts "installing #{to_install.size} plugin(s)..."
      install_parallel(to_install)
    end

    if to_update.any?
      puts "updating #{to_update.size} plugin(s)..."
      update_parallel(to_update)
    end

    if to_install.empty? && to_update.empty? && to_uninstall.empty?
      puts "all plugins are synced"
    end
    
    save_state
  end

  def list_plugins(show_all = false)
    installed = Dir.children(@plugins_dir).sort
    opt_plugins = Dir.children(@opt_dir).sort if Dir.exist?(@opt_dir)

    if installed.empty? && (opt_plugins.nil? || opt_plugins.empty?)
      puts "no plugins installed"
    else
      puts "start plugins (#{installed.count}):"
      installed.each do |plugin|
        display_plugin_info(plugin, show_all)
      end

      if opt_plugins && !opt_plugins.empty?
        puts ""
        puts "opt plugins (#{opt_plugins.count}):"
        opt_plugins.each do |plugin|
          display_plugin_info(plugin, show_all)
        end
      end

      uninstalled = @plugins_list.reject { |p| installed.include?(plugin_name_from_url(p)) }
      unless uninstalled.empty?
        puts ""
        puts "plugins in config but not installed:"
        uninstalled.each do |plugin|
          puts "  - #{plugin_name_from_url(plugin)}"
        end
      end
    end
  end

  def show_status
    installed = Dir.children(@plugins_dir).sort

    puts "plugin status:"
    puts ""
    puts "configuration: #{@plugins_list.count} plugins defined"
    puts "installed: #{installed.count} plugins"
    puts ""

    outdated = []
    installed.each do |name|
      path = "#{@plugins_dir}/#{name}"
      next unless File.exist?("#{path}/.git")

      Dir.chdir(path) do
        current_hash = `git rev-parse HEAD 2>/dev/null`.strip
        remote_hash = `git ls-remote origin HEAD 2>/dev/null`.strip.split.first

        if remote_hash && current_hash != remote_hash
          outdated << name
        end
      end
    end

    unless outdated.empty?
      puts "outdated plugins:"
      outdated.each { |name| puts "  - #{name}" }
      puts ""
    end

    installed.each do |name|
      path = "#{@plugins_dir}/#{name}"
      if File.exist?("#{path}/.git")
        Dir.chdir(path) do
          last_commit = `git log -1 --format=%cr 2>/dev/null`.strip
          current_branch = `git rev-parse --abbrev-ref HEAD 2>/dev/null`.strip
          current_hash = `git rev-parse --short HEAD 2>/dev/null`.strip
          puts "#{name} (#{current_hash})"
          puts "  branch: #{current_branch}"
          puts "  updated: #{last_commit}" unless last_commit.empty?
        end
      else
        puts "#{name} (not git-managed)"
      end
      puts ""
    end
  end

  def create_freeze_file
    freeze_data = {}

    Dir.children(@plugins_dir).each do |name|
      path = "#{@plugins_dir}/#{name}"
      next unless File.exist?("#{path}/.git")

      Dir.chdir(path) do
        commit_hash = `git rev-parse HEAD 2>/dev/null`.strip
        freeze_data[name] = commit_hash unless commit_hash.empty?
      end
    end

    freeze_file = "scion_freeze_#{Time.now.strftime('%Y%m%d_%H%M%S')}.json"
    File.write(freeze_file, JSON.pretty_generate(freeze_data))
    puts "freeze file created: #{freeze_file}"
  end

  def restore_from_freeze
    freeze_files = Dir.glob("scion_freeze_*.json").sort.reverse

    if freeze_files.empty?
      puts "no freeze files found"
      return
    end

    puts "available freeze files:"
    freeze_files.each_with_index { |f, i| puts "  #{i}: #{f}" }
    print "select file to restore (0-#{freeze_files.size - 1}): "
    selection = gets.chomp.to_i

    return unless freeze_files[selection]

    freeze_data = JSON.parse(File.read(freeze_files[selection]))

    freeze_data.each do |name, target_hash|
      path = "#{@plugins_dir}/#{name}"
      if Dir.exist?(path) && File.exist?("#{path}/.git")
        Dir.chdir(path) do
          current_hash = `git rev-parse HEAD 2>/dev/null`.strip
          if current_hash != target_hash
            puts "restoring #{name} to #{target_hash[0..7]}..."
            system("git fetch --depth=1 origin #{target_hash} 2>/dev/null")
            system("git checkout #{target_hash} 2>/dev/null")
          else
            puts "#{name} already at target version"
          end
        end
      else
        puts "warning: #{name} not installed, skipping"
      end
    end
  end

  private

  def ensure_directories_exist
    [@plugins_dir, @opt_dir].each do |dir|
      FileUtils.mkdir_p(dir) unless Dir.exist?(dir)
    end
  end

  def load_state
    @state = if File.exist?(@state_file)
      JSON.parse(File.read(@state_file))
    else
      { "installed" => {}, "last_update" => nil }
    end
  end

  def save_state
    File.write(@state_file, JSON.pretty_generate(@state))
  end

  def plugin_to_url(plugin)
    return plugin if plugin.include?("://")
    "https://github.com/#{plugin}"
  end

  def plugin_name_from_url(url_or_spec)
    url = plugin_to_url(url_or_spec)
    File.basename(url, ".git")
  end

  def find_plugin_in_config(name)
    @plugins_list.find do |plugin|
      plugin_name_from_url(plugin) == name
    end
  end

  def plugin_in_config?(name)
    !find_plugin_in_config(name).nil?
  end

  def install_single_plugin(plugin)
    url = plugin_to_url(plugin)
    name = plugin_name_from_url(plugin)
    target_path = "#{@plugins_dir}/#{name}"

    if Dir.exist?(target_path)
      return false
    end

    system("git clone #{url} #{target_path} --depth=1 --quiet 2>/dev/null")

    if Dir.exist?(target_path)
      Dir.chdir(target_path) do
        commit_hash = `git rev-parse HEAD 2>/dev/null`.strip
        @state["installed"][name] = commit_hash
      end
      puts "  installed #{name}"
      true
    else
      puts "  failed to install #{name}"
      false
    end
  end

  def install_parallel(plugins)
    queue = Queue.new
    plugins.each { |p| queue << p }
    
    threads = (1..[Etc.nprocessors, plugins.size].min).map do
      Thread.new do
        while !queue.empty?
          plugin = queue.pop(true) rescue nil
          install_single_plugin(plugin) if plugin
        end
      end
    end
    
    threads.each(&:join)
  end

  def update_single_plugin(name)
    path = "#{@plugins_dir}/#{name}"
    
    Dir.chdir(path) do
      before_hash = `git rev-parse HEAD 2>/dev/null`.strip
      system("git pull --depth=1 --quiet 2>/dev/null")
      after_hash = `git rev-parse HEAD 2>/dev/null`.strip
      
      if before_hash != after_hash
        @state["installed"][name] = after_hash
        puts "  updated #{name} (#{before_hash[0..7]} -> #{after_hash[0..7]})"
      else
        puts "  #{name} already up to date"
      end
    end
  end

  def update_parallel(plugins)
    queue = Queue.new
    plugins.each { |p| queue << p }
    
    threads = (1..[Etc.nprocessors, plugins.size].min).map do
      Thread.new do
        while !queue.empty?
          plugin = queue.pop(true) rescue nil
          update_single_plugin(plugin) if plugin
        end
      end
    end
    
    threads.each(&:join)
  end

  def display_plugin_info(plugin, show_all)
    in_config = plugin_in_config?(plugin)
    status = in_config ? "+" : "-"

    if show_all && @state["installed"][plugin]
      hash = @state["installed"][plugin][0..7]
      puts "  #{status} #{plugin} (@ #{hash})"
    else
      puts "  #{status} #{plugin}"
    end
  end
end

if __FILE__ == $0
  begin
    require 'etc'
    PluginManager.run
  rescue Interrupt
    puts ""
    puts "interrupted by user"
    exit 1
  rescue => e
    puts "error: #{e.message}"
    exit 1
  end
end
