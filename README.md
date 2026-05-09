Fork of [this amazing plugin manager](https://codeberg.org/arkboi/vim-graft) -- more minimal

VIM/NVIM scion is a plugin manager for VIM/NVIM written and configured in [Ruby](https://www.ruby-lang.org/en/).

Run `./scion.rb --help` for more information/help.
Addiotionally, you could utilize the Rakefile by running 
`rake -- --help`, instead.

WARNING! The middle dashes are required!

WARNING! The path `~/.local/share/nvim` will NOT work, please use `~/.config/nvim` instead, as that will!


## dependencies:
- ruby (<=25)
- git
- fileutils
- optparse
- json
- thread
#### optional
- etc
#### runtime
- config.rb


To install the aforementioned:

`sudo apt install ruby git`
`sudo pacman -S ruby git`
`sudo emerge --ask dev-lang/ruby dev-vcs/git`
