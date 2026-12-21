import { defineHexConfig } from "@hex/commands"

export default defineHexConfig({
  transformations: {
    // The speech model writes a spoken "dot files" as ".files" joined to the
    // word before it ("the.files"), which no whole-word vocabulary rule matches.
    dotfiles: {
      name: "dotfiles",
      description: 'Write ".files" as "dotfiles", apart from the word before it',
      transform: (text) =>
        text.replace(/(\w)?\.files\b/gi, (_match, before?: string) =>
          before ? `${before} dotfiles` : "dotfiles"),
    },
  },
})
