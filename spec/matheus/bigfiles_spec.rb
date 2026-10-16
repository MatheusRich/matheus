require "spec_helper"
require "tmpdir"

RSpec.describe Matheus::Bigfiles do
  describe "#call" do
    around do |example|
      Dir.mktmpdir { |dir| @dir = dir and example.run }
    end

    it "lists the files by line count, largest first" do
      write "small.rb", lines: 1
      write "app/models/user.rb", lines: 300
      write "app/models/post.rb", lines: 40

      expect { call(@dir) }.to output(<<~TABLE).to_stdout
        PATH                 LINES
        app/models/user.rb     300
        app/models/post.rb      40
        small.rb                 1
      TABLE
    end

    it "counts a last line without a newline" do
      write "a.rb", content: "one\ntwo"

      expect { call(@dir) }.to output(/a\.rb\s+2$/).to_stdout
    end

    it "skips binary files" do
      write "image.png", content: "\x89PNG\0\0\n\n\n"
      write "a.rb", lines: 1

      expect { call(@dir) }.not_to output(/image\.png/).to_stdout
    end

    it "skips hidden files and directories outside git" do
      write ".env", lines: 5
      write ".cache/big.rb", lines: 500
      write "a.rb", lines: 1

      expect { call(@dir) }.not_to output(/\.env|big\.rb/).to_stdout
    end

    it "lists only the tracked files in a git repo" do
      write "tracked.rb", lines: 2
      write "untracked.rb", lines: 50
      git "init", "-q"
      git "add", "tracked.rb"

      expect { call(@dir) }.to output(<<~TABLE).to_stdout
        PATH         LINES
        tracked.rb       2
      TABLE
    end

    it "skips tracked files that were deleted" do
      write "gone.rb", lines: 2
      write "kept.rb", lines: 1
      git "init", "-q"
      git "add", "."
      File.delete(File.join(@dir, "gone.rb"))

      expect { call(@dir) }.not_to output(/gone\.rb/).to_stdout
    end

    it "shows at most the given count" do
      write "a.rb", lines: 3
      write "b.rb", lines: 2
      write "c.rb", lines: 1

      expect { call(@dir, "2") }.to output(<<~TABLE).to_stdout
        PATH   LINES
        a.rb       3
        b.rb       2
      TABLE
    end

    it "shows 20 files by default" do
      21.times { write "file#{_1}.rb", lines: 1 }

      expect { call(@dir) }.to output(satisfy { _1.lines.size == 21 }).to_stdout
    end

    it "uses the current directory by default" do
      write "a.rb", lines: 1

      expect { Dir.chdir(@dir) { call } }.to output(/a\.rb/).to_stdout
    end

    it "skips each path that contains an excluded text" do
      write "app/models/user.rb", lines: 3
      write "spec/models/user_spec.rb", lines: 2
      write "db/schema.rb", lines: 1

      expect { call(@dir, "-x", "spec/,schema") }.to output(<<~TABLE).to_stdout
        PATH                 LINES
        app/models/user.rb       3
      TABLE
    end

    it "accepts the exclude option more than once and in any position" do
      write "app.rb", lines: 3
      write "spec.rb", lines: 2
      write "test.rb", lines: 1

      expect { call(@dir, "-x", "spec", "5", "--exclude", "test") }.to output(<<~TABLE).to_stdout
        PATH     LINES
        app.rb       3
      TABLE
    end

    it "excludes by path, not by line count" do
      write "a.rb", lines: 12

      expect { call(@dir, "-x", "12") }.to output(/a\.rb/).to_stdout
    end

    it "fails when the directory does not exist" do
      result = described_class.new.call([File.join(@dir, "nope")])

      expect(result.error).to start_with("no such directory")
    end

    ["0", "ten"].each do |count|
      it "fails when the count is #{count.inspect}" do
        result = described_class.new.call([@dir, count])

        expect(result.error).to eq("count must be a positive number")
      end
    end

    it "fails when given an unknown option" do
      result = described_class.new.call(["-q"])

      expect(result.error).to eq("invalid option: -q")
    end

    it "fails when given too many arguments" do
      result = described_class.new.call([@dir, "5", "extra"])

      expect(result.error).to start_with("Usage: bigfiles")
    end
  end

  def call(*args)
    described_class.new.call(args)
  end

  def write(path, lines: nil, content: "line\n" * lines)
    full_path = File.join(@dir, path)
    FileUtils.mkdir_p(File.dirname(full_path))
    File.binwrite(full_path, content)
  end

  def git(*args)
    system("git", "-C", @dir, *args, exception: true)
  end
end
