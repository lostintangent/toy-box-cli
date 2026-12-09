/// The shell completions `toy completions <shell>` prints, for zsh, bash and fish: `toy`'s commands, its flags, a host
/// for the address, and the shells `completions` takes.
public enum Completions {
    public static let shells = ["zsh", "bash", "fish"]

    public static func script(for shell: String) -> String? {
        switch shell {
        case "zsh": zsh
        case "bash": bash
        case "fish": fish
        default: nil
        }
    }

    /// Loaded by `source <(toy completions zsh)`, or saved as `_toy` in a folder on `fpath`.
    private static let zsh = #"""
        #compdef toy

        _toy() {
          local -a commands
          commands=(
            'update:Update toy to its newest release'
            'completions:Print completions for zsh, bash or fish'
          )
          if (( CURRENT == 3 )) && [[ $words[2] == completions ]]; then
            _values shell zsh bash fish
            return
          fi
          (( CURRENT > 2 )) && [[ $words[2] == (update|completions) ]] && return
          _arguments -s \
            '(- *)'{-h,--help}'[Print how to use toy]' \
            '(- *)--version[Print the version]' \
            '--once[Print the channel list once it is live, saving nothing]' \
            '--reduce-motion[Hold every motion still]' \
            '--no-color[Draw without color]' \
            '1: :{_describe command commands; _hosts}'
        }

        if [[ $funcstack[1] == _toy ]]; then
          _toy "$@"
        else
          compdef _toy toy
        fi

        """#

    /// Loaded by `source <(toy completions bash)`.
    private static let bash = #"""
        _toy() {
          local current=${COMP_WORDS[COMP_CWORD]}
          if (( COMP_CWORD == 2 )) && [[ ${COMP_WORDS[1]} == completions ]]; then
            COMPREPLY=($(compgen -W "zsh bash fish" -- "$current"))
          elif (( COMP_CWORD > 1 )) && [[ ${COMP_WORDS[1]} == update || ${COMP_WORDS[1]} == completions ]]; then
            COMPREPLY=()
          elif [[ $current == -* ]]; then
            COMPREPLY=($(compgen -W "--once --reduce-motion --no-color --version --help" -- "$current"))
          elif (( COMP_CWORD == 1 )); then
            COMPREPLY=($(compgen -W "update completions" -A hostname -- "$current"))
          fi
        }
        complete -F _toy toy

        """#

    /// Loaded by `toy completions fish | source`, or saved as `toy.fish` in `~/.config/fish/completions`.
    private static let fish = #"""
        complete -c toy -f
        complete -c toy -n __fish_use_subcommand -a update -d 'Update toy to its newest release'
        complete -c toy -n __fish_use_subcommand -a completions -d 'Print completions for zsh, bash or fish'
        complete -c toy -n __fish_use_subcommand -a '(__fish_print_hostnames)' -d 'A Toy Box server'
        complete -c toy -n '__fish_seen_subcommand_from completions' -a 'zsh bash fish'
        complete -c toy -n 'not __fish_seen_subcommand_from update completions' -l once -d 'Print the channel list once it is live, saving nothing'
        complete -c toy -n 'not __fish_seen_subcommand_from update completions' -l reduce-motion -d 'Hold every motion still'
        complete -c toy -n 'not __fish_seen_subcommand_from update completions' -l no-color -d 'Draw without color'
        complete -c toy -n __fish_use_subcommand -l version -d 'Print the version'
        complete -c toy -n __fish_use_subcommand -s h -l help -d 'Print how to use toy'

        """#
}
