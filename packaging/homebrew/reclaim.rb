# Homebrew formula for the reclaim command. scripts/update-tap.sh fills in VERSION and SHA256 from dist/.
class Reclaim < Formula
  desc "Find and clean what developer tools leave on your Mac"
  homepage "https://reclaim.mostofa.me"
  url "https://github.com/kstmostofa/reclaim/releases/download/v{{VERSION}}/reclaim-cli.tar.gz"
  version "{{VERSION}}"
  sha256 "{{CLI_SHA256}}"
  license "MIT"

  depends_on :macos

  def install
    bin.install "reclaim"
  end

  test do
    assert_match version.to_s, shell_output("#{bin}/reclaim --version")
    assert_match "Scanned", shell_output("#{bin}/reclaim scan #{testpath} --no-app-settings")
  end
end
