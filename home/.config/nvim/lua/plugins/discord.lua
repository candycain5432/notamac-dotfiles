-- Discord Rich Presence: shows what you're editing on your Discord profile
return {
  {
    "vyfor/cord.nvim",
    build = ":Cord update",
    event = "VeryLazy",
    opts = {
      text = {
        workspace = "On Arch", -- shown instead of "In <folder name>"
      },
    },
  },
}
