$env.config.show_banner = false
$env.config.edit_mode = "vi"
$env.EDITOR = "nvim"

# save epubs 
export def mv-epub [] {
    let count = glob ~/Downloads/*.epub | length
    if $count == 0 {
        error make {msg: 'No Ebooks found!'}
    }

    mv ~/Downloads/*.epub ~/Documents/EPUB/

    print $'Moved ($count) Ebooks!'
}

# # open epub library 
# export def library [] {
#     if (which metapub | length) <= 0 {
#         error make {msg: 'metapub is not installed'}
#     }
#
#     let books = ls ~/Documents/EPUB/*.epub | get name | to text | metapub | from json
#
#     $books
#     | par-each {$"($in.title), ($in.path)"}
#     | to text
#     | fzf --delimiter , --with-nth {1} --accept-nth {2} --preview 'epy --dump {2}' --bind "enter:become(epy {2})"
# }
