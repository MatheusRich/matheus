# frozen_string_literal: true

require "optparse"

module Matheus
  # Usage:
  #    $ bigfiles
  #    $ bigfiles app 10
  #    $ bigfiles app -x spec/,schema
  #    Lists text files by line count, largest first. In a git repo, only
  #    tracked files count.
  class Bigfiles < Command
    DEFAULT_COUNT = 20

    def call(args)
      excludes = []
      parser = OptionParser.new do |opts|
        opts.banner = "Usage: bigfiles [dir] [count] [-x text[,text...]]"
        opts.on("-x", "--exclude TEXTS", Array, "Skip each path that contains one of the texts") { excludes.concat(_1) }
      end
      dir, count, *rest = parser.parse(args)
      dir ||= "."
      count = Integer(count || DEFAULT_COUNT, exception: false)

      return Failure(parser.banner) if rest.any?
      return Failure("no such directory: #{dir}") unless File.directory?(dir)
      return Failure("count must be a positive number") unless count&.positive?

      print_table(largest_files(dir, excludes, count))
    rescue OptionParser::ParseError => e
      Failure(e.message)
    end

    private

    def largest_files(dir, excludes, count)
      files_in(dir)
        .reject { |path| excludes.any? { path.include?(_1) } }
        .filter_map { |path| line_count(File.join(dir, path))&.then { [path, _1] } }
        .sort_by { |path, lines| [-lines, path] }
        .first(count)
    end

    def files_in(dir)
      paths = if git_repo?(dir)
        IO.popen(["git", "-C", dir, "ls-files", "-z"], &:read).split("\0")
      else
        Dir.glob("**/*", base: dir)
      end

      paths.select { File.file?(File.join(dir, _1)) }
    end

    def git_repo?(dir)
      system("git", "-C", dir, "rev-parse", "--is-inside-work-tree", out: File::NULL, err: File::NULL)
    end

    # A NUL byte marks a binary file, like grep does.
    def line_count(path)
      content = File.binread(path)
      return if content.include?("\0")

      content.each_line.count
    end

    def print_table(rows)
      width = [*rows.map(&:first), "PATH"].map(&:size).max
      line_format = "%-#{width}s  %6s"

      puts format(line_format, "PATH", "LINES")
      rows.each { |path, lines| puts format(line_format, path, lines) }
    end
  end
end
