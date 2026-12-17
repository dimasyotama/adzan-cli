class Adzan < Formula
  desc "Prayer times and the adhan, in your terminal"
  homepage "https://github.com/dimasyotama/adzan-cli"
  version "0.1.6"

  on_macos do
    on_arm do
      url "https://github.com/dimasyotama/adzan-cli/releases/download/v0.1.6/adzan-0.1.6-darwin-arm64.tar.gz"
      sha256 "2aa64c0ee4aa50f5a23b6395a335baab1c7edb5251c5565d0a27968f98edaaf9"
    end
    on_intel do
      url "https://github.com/dimasyotama/adzan-cli/releases/download/v0.1.6/adzan-0.1.6-darwin-amd64.tar.gz"
      sha256 "c5dd88b6a10b7a2541f50673a6d95db88351bf7b99dba6a85b3127425e72ead4"
    end
  end

  on_linux do
    on_arm do
      url "https://github.com/dimasyotama/adzan-cli/releases/download/v0.1.6/adzan-0.1.6-linux-arm64.tar.gz"
      sha256 "2f0467ef7223a2ab20aa1fbad7fbe64947f46991b8f47b15dff4636931d7018e"
    end
    on_intel do
      url "https://github.com/dimasyotama/adzan-cli/releases/download/v0.1.6/adzan-0.1.6-linux-amd64.tar.gz"
      sha256 "22c3f478cba005139f0f7fa7c093df4449850c6a7a0743d7d7d9c4239b04f982"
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
