// Tells Zed how to start the Vex compiler's language server, "vexc --lsp". Zed does the rest: it sends
// it the .vex files as they are typed, and shows what it answers.
// Zed only asks here when the settings do not say where vexc is, in "lsp": { "vexc": { "binary": ... } }.
use zed_extension_api::{
    self as zed,
    lsp::{Completion, CompletionKind},
    CodeLabel, CodeLabelSpan, LanguageServerId, Result,
};

struct Vex;

impl zed::Extension for Vex {
    fn new() -> Self {
        Vex
    }

    fn language_server_command(
        &mut self,
        _server: &LanguageServerId,
        worktree: &zed::Worktree,
    ) -> Result<zed::Command> {
        let vexc = worktree.which("vexc").ok_or(
            "vexc is not on your PATH. Install it, or write where it is in the settings of Zed: \
             \"lsp\": { \"vexc\": { \"binary\": { \"path\": \"/path/to/vexc\", \"arguments\": [\"--lsp\"] } } }",
        )?;
        Ok(zed::Command {
            command: vexc,
            args: vec!["--lsp".to_string()],
            env: worktree.shell_env(),
        })
    }

    // A suggestion with all that the server says of it, like "append(value: Integer): List<Integer>".
    // By itself, Zed leaves out what comes right after the name: the arguments, or the type of one.
    fn label_for_completion(
        &self,
        _server: &LanguageServerId,
        completion: Completion,
    ) -> Option<CodeLabel> {
        let details = completion.label_details?;
        let takes = details.detail?;
        let name = completion.label;
        let color = match completion.kind? {
            CompletionKind::Function => "function",
            CompletionKind::Constructor => "type",
            CompletionKind::Property => "variable.parameter",
            _ => "variable",
        };
        let gives = details.description.map_or(String::new(), |gives| format!(": {gives}"));
        Some(CodeLabel {
            filter_range: (0..name.len()).into(),
            spans: vec![
                CodeLabelSpan::literal(name, Some(color.to_string())),
                CodeLabelSpan::literal(takes + &gives, None),
            ],
            code: String::new(),
        })
    }
}

zed::register_extension!(Vex);
