use super::*;

fn listed_tools(args: &[&str]) -> Vec<String> {
    let responses = serve(
        &[json!({ "jsonrpc": "2.0", "id": 1, "method": "tools/list" })],
        args,
    );
    responses[0]["result"]["tools"]
        .as_array()
        .expect("tools")
        .iter()
        .map(|tool| tool["name"].as_str().expect("name").to_string())
        .collect()
}

#[test]
fn mcp_server_hides_launch_batch_and_session_gc_until_each_is_allowed() {
    let default = listed_tools(&[]);
    for name in ["desktop_launch", "desktop_batch", "desktop_session_gc"] {
        assert!(!default.iter().any(|tool| tool == name), "{name}");
    }
    assert!(default.iter().any(|tool| tool == "desktop_snapshot"));
    let opted_in = listed_tools(&["--allow-launch", "--allow-batch"]);
    assert!(opted_in.iter().any(|tool| tool == "desktop_launch"));
    assert!(opted_in.iter().any(|tool| tool == "desktop_batch"));
    assert!(!opted_in.iter().any(|tool| tool == "desktop_session_gc"));
}

#[test]
fn mcp_server_refuses_force_and_unlisted_tools_before_anything_runs() {
    let responses = serve(
        &[
            call(
                1,
                "desktop_press",
                json!({ "combo": "win+r", "force": true }),
            ),
            call(2, "desktop_batch", json!({ "commands_json": "[]" })),
            call(3, "desktop_launch", json!({ "app": "notepad" })),
        ],
        &[],
    );
    let force = &responses[0]["result"];
    assert_eq!(force["isError"], true, "{force}");
    assert!(
        force["content"][0]["text"]
            .as_str()
            .is_some_and(|text| text.contains("Unknown argument 'force'")),
        "{force}"
    );
    assert_eq!(responses[1]["error"]["code"], -32602, "{responses:?}");
    assert_eq!(responses[2]["error"]["code"], -32602, "{responses:?}");
}

#[test]
fn a_child_started_by_the_server_refuses_commands_outside_its_limits() {
    let run = |allow: &str| {
        let output = binary()
            .args(["batch", "[]"])
            .env("AGENT_DESKTOP_MCP_ALLOW", allow)
            .output()
            .expect("binary runs");
        serde_json::from_slice::<Value>(&output.stdout).expect("one JSON envelope")
    };
    let refused = run("");
    assert_eq!(refused["ok"], false, "{refused}");
    assert_eq!(refused["error"]["code"], "POLICY_DENIED", "{refused}");
    let allowed = run("batch");
    assert_ne!(allowed["error"]["code"], "POLICY_DENIED", "{allowed}");
}

#[test]
fn file_output_without_a_session_stops_the_server_instead_of_guessing_a_directory() {
    let output = binary()
        .args(["mcp", "--allow-file-write"])
        .env_remove("AGENT_DESKTOP_SESSION")
        .stdin(Stdio::null())
        .output()
        .expect("binary runs");
    assert_eq!(output.status.code(), Some(2));
    assert!(String::from_utf8_lossy(&output.stderr).contains("--session"));
}

#[test]
fn session_gc_has_its_own_opt_in_separate_from_file_output() {
    let gc = listed_tools(&["--allow-session-gc"]);
    assert!(gc.iter().any(|tool| tool == "desktop_session_gc"));
    assert!(!gc.iter().any(|tool| tool == "desktop_launch"));
    let session = format!("gcsplit{}", std::process::id());
    let home = std::env::temp_dir().join(format!("agent-desktop-mcp-home-{}", std::process::id()));
    let files = binary()
        .args(["mcp", "--allow-file-write", "--session", &session])
        .env("AGENT_DESKTOP_HOME", &home)
        .stdin(Stdio::null())
        .output()
        .expect("binary runs");
    let created = home.join("sessions").join(&session).join("mcp-output");
    let made = created.is_dir();
    let _ = std::fs::remove_dir_all(&home);
    assert!(
        files.status.success(),
        "{}",
        String::from_utf8_lossy(&files.stderr)
    );
    assert!(made, "the server creates the output directory at startup");
}

#[test]
fn close_app_has_no_force_over_mcp() {
    let responses = serve(
        &[call(
            1,
            "desktop_close_app",
            json!({ "app": "agent-desktop-no-such-app", "force": true }),
        )],
        &[],
    );
    let result = &responses[0]["result"];
    assert_eq!(result["isError"], true, "{result}");
    assert!(
        result["content"][0]["text"]
            .as_str()
            .is_some_and(|text| text.contains("Unknown argument 'force'")),
        "{result}"
    );
}

#[test]
fn sandbox_changes_need_their_own_opt_in_and_the_exec_shortcut_obeys_it() {
    let default = listed_tools(&[]);
    assert!(default.iter().any(|tool| tool == "desktop_sandbox_list"));
    for name in [
        "desktop_sandbox_install",
        "desktop_sandbox_create",
        "desktop_sandbox_start",
        "desktop_sandbox_stop",
        "desktop_sandbox_rm",
        "desktop_sandbox_exec",
    ] {
        assert!(!default.iter().any(|tool| tool == name), "{name}");
    }
    let opted_in = listed_tools(&["--allow-sandbox"]);
    assert!(opted_in.iter().any(|tool| tool == "desktop_sandbox_exec"));

    let run = |allow: &str| {
        let output = binary()
            .args([
                "sandbox",
                "exec",
                "agent-desktop-no-such-box",
                "--",
                "version",
            ])
            .env("AGENT_DESKTOP_MCP_ALLOW", allow)
            .output()
            .expect("binary runs");
        serde_json::from_slice::<Value>(&output.stdout).expect("one JSON envelope")
    };
    let refused = run("launch,batch");
    assert_eq!(refused["error"]["code"], "POLICY_DENIED", "{refused}");
    let allowed = run("sandbox");
    assert_ne!(allowed["error"]["code"], "POLICY_DENIED", "{allowed}");
}
