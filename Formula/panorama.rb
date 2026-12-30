class Panorama < Formula
  desc "Window zones and zone sharing for ultrawide displays"
  homepage "https://github.com/eazyfresh-org/homebrew-panorama"
  # Archive jointe à la release : GitHub compte ses téléchargements (onglet Releases).
  url "https://github.com/eazyfresh-org/homebrew-panorama/releases/download/v0.3.0/panorama-0.3.0.tar.gz"
  sha256 "140e68e306fec05dda833cf513e5d207431db94daebd61fe88bfdac1651caed3"
  license "MIT"

  depends_on macos: :ventura

  def install
    # Les releases joignent l'app déjà compilée (universelle) : rien à compiler. Sans elle, on la compile.
    if File.exist?("prebuilt/Panorama.app")
      prefix.install "prebuilt/Panorama.app"
    else
      system "scripts/build.sh"
      prefix.install "build/Panorama.app"
    end

    inreplace "panorama.sh", "@APP@", "#{opt_prefix}/Panorama.app"
    bin.install "panorama.sh" => "panorama"
  end

  def caveats
    <<~EOS
      Start the app, and run this again after each update:
        panorama
      macOS then asks again for Accessibility and Screen Recording.
      Before uninstalling:
        panorama --uninstall
    EOS
  end

  test do
    system prefix/"Panorama.app/Contents/MacOS/Panorama", "--selftest"
    assert_match version.to_s, shell_output("#{bin}/panorama --version")
  end
end
