module Shellwords
  SAFE = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-.,:+/@"

  def self.escape(text)
    text = text.to_s
    return "''" if text.empty?
    text.chars.map { |c| c == "\n" ? "'\n'" : SAFE.include?(c) ? c : "\\#{c}" }.join
  end

  def self.join(words)
    words.map { |word| escape(word) }.join(" ")
  end

  def self.split(line)
    words = []
    word = nil
    quote = nil
    start = nil
    chars = line.chars
    i = 0
    while i < chars.size
      c = chars[i]
      if quote
        if c == quote
          quote = nil
        elsif c == "\\" && quote == '"' && ["$", "`", '"', "\\", "\n"].include?(chars[i + 1])
          i += 1
          word << chars[i]
        else
          word << c
        end
      elsif c == "'" || c == '"'
        quote = c
        start = i
        word ||= ""
      elsif c == " " || c == "\t" || c == "\n"
        words << word if word
        word = nil
      else
        i += 1 if c == "\\" && i + 1 < chars.size
        (word ||= "") << chars[i]
      end
      i += 1
    end
    raise ArgumentError, "Unmatched quote at #{start}: ...#{chars[start]}" if quote
    words << word if word
    words
  end

  class << self
    alias shellescape escape
    alias shelljoin join
    alias shellsplit split
    alias shellwords split
  end
end

class String
  def shellescape
    Shellwords.escape(self)
  end

  def shellsplit
    Shellwords.split(self)
  end
end

class Array
  def shelljoin
    Shellwords.join(self)
  end
end
