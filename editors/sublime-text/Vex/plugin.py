"""Starts the Vex language server, vexc --lsp, through the LSP package.

The command and the files it serves are in Vex.sublime-settings.
"""

from LSP.plugin import LspPlugin


class VexLanguageServer(LspPlugin):
    pass


def plugin_loaded() -> None:
    VexLanguageServer.register()


def plugin_unloaded() -> None:
    VexLanguageServer.unregister()
