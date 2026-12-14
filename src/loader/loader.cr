require "base64"
require "compress/gzip"
require "./string_encoder"

module BakedFileSystem
  module Loader
    class Error < Exception
    end

    def self.load(io, root_path)
      if !File.exists?(root_path)
        raise Error.new "path does not exist: #{root_path}"
      elsif !File.directory?(root_path)
        raise Error.new "path is not a directory: #{root_path}"
      elsif !File::Info.readable?(root_path)
        raise Error.new "path is not readable: #{root_path}"
      end

      root_path_length = root_path.size

      files = Dir.glob(Path[root_path].to_posix.join("**", "*"))
        # Reject directories
        .reject { |path| File.directory?(path) }
        # A fixed order: the order a directory is read in belongs to the filesystem
        .sort!

      files.each do |path|
        io << "bake_file BakedFileSystem::BakedFile.new(\n"
        io << "  path:            " << Path[path[root_path_length..]].to_posix.to_s.dump << ",\n"
        io << "  size:            " << File.info(path).size << ",\n"
        compressed = path.ends_with?("gz")

        io << "  compressed:      " << compressed << ",\n"

        File.open(path, "rb") do |file|
          io << "  slice:         \""

          StringEncoder.open(io) do |encoder|
            if compressed
              IO.copy file, encoder
            else
              Compress::Gzip::Writer.open(encoder) do |writer|
                # No timestamp in the member's header (MTIME 0 = "not available", RFC 1952).
                # The default is the time of the build, which made two builds of one source
                # differ in every embedded file.
                writer.header.modification_time = Time.unix(0)
                IO.copy file, writer
              end
            end

            io << "\".to_slice,\n"
          end
        end

        io << ")\n"
        io << "\n"
      end
    end
  end
end
