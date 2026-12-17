class Adzan < Formula
  desc "Prayer times and the adhan, in your terminal"
  homepage "https://github.com/dimasyotama/adzan-cli"
  version "0.1.5"

  on_macos do
    on_arm do
      url "https://github.com/dimasyotama/adzan-cli/releases/download/v0.1.5/adzan-0.1.5-darwin-arm64.tar.gz"
      sha256 "560f97db45322c8d8757c8c2a99463e6331f3a9e3f508cff303f844c0c927aa4"
    end
    on_intel do
      url "https://github.com/dimasyotama/adzan-cli/releases/download/v0.1.5/adzan-0.1.5-darwin-amd64.tar.gz"
      sha256 "47ec0f75916fd7383e624e2ac35a4f1c2fb13331e72d26360093ccec7bffe85b"
    end
  end

  on_linux do
    on_arm do
      url "https://github.com/dimasyotama/adzan-cli/releases/download/v0.1.5/adzan-0.1.5-linux-arm64.tar.gz"
      sha256 "72456abfdae12f523f75be62155435fb5caf9ccfc7971f8830b98d14faf4e00b"
    end
    on_intel do
      url "https://github.com/dimasyotama/adzan-cli/releases/download/v0.1.5/adzan-0.1.5-linux-amd64.tar.gz"
      sha256 "64e3c9d7f47fc7a147cfa2f1dd720dbb6a321a4cb993a03f08d9cf7c4b9e74cc"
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
