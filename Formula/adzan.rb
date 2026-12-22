class Adzan < Formula
  desc "Prayer times and the adhan, in your terminal"
  homepage "https://github.com/dimasyotama/adzan-cli"
  license "MIT"
  version "0.1.7"

  on_macos do
    on_arm do
      url "https://github.com/dimasyotama/adzan-cli/releases/download/v0.1.7/adzan-0.1.7-darwin-arm64.tar.gz"
      sha256 "f45ea01f412765d71ede4586890dab243c214a840a2ccca02d5772460226a95d"
    end
    on_intel do
      url "https://github.com/dimasyotama/adzan-cli/releases/download/v0.1.7/adzan-0.1.7-darwin-amd64.tar.gz"
      sha256 "e024b76be7a2df2a4201d6bcbcf2ccce5cf4e0c176527c59d7581ee02b0491f0"
    end
  end

  on_linux do
    on_arm do
      url "https://github.com/dimasyotama/adzan-cli/releases/download/v0.1.7/adzan-0.1.7-linux-arm64.tar.gz"
      sha256 "ac8431bc77868e7cbbe9cfd8a748a2a82cdcc5fb7d8975c92c118f3dbe32f320"
    end
    on_intel do
      url "https://github.com/dimasyotama/adzan-cli/releases/download/v0.1.7/adzan-0.1.7-linux-amd64.tar.gz"
      sha256 "ebee442dd05e4b5342f59d9cc9662a9bcd178e804d0f202fb3ef6feedcb8bc3c"
    end
  end

  def install
    bin.install "adzan"
    bin.install "adzand"
    bin.install "adzantray" if File.exist?("adzantray")
    bin.install "adzanwidget" if File.exist?("adzanwidget")
  end

  service do
    run [opt_bin/"adzand"]
    keep_alive successful_exit: false
    log_path var/"log/adzan.log"
    error_log_path var/"log/adzan.log"
  end

  test do
    assert_match version.to_s, shell_output("#{bin}/adzan version")
  end
end
