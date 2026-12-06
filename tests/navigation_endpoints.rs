#![allow(clippy::needless_return)]

mod common;
use anyhow::Result;
use common::init_nav;
use libmathcat::interface::{do_navigate_command, get_navigation_mathml_id, set_navigation_node, set_preference};

fn assert_move(command: &str, id: &str, words: &[&str]) -> Result<()> {
    let speech = do_navigate_command(command)?;
    assert_eq!(get_navigation_mathml_id()?.0, id, "{command}: {speech}");
    for word in words {
        assert!(speech.contains(word), "{command}: expected {word:?} in {speech:?}");
    }
    return Ok(());
}

/// Endpoint reads announce their target and leave the navigation cursor in place.
#[test]
fn endpoint_reads_keep_position() -> Result<()> {
    let mathml = "<math id='root'><mn id='first'>7</mn><mo>+</mo><mfrac id='frac'>
        <mrow><mi id='x'>x</mi><mo id='plus'>+</mo><mi id='y'>y</mi></mrow>
        <mn id='den'>5</mn></mfrac><mo>+</mo><mi id='z'>z</mi></math>";
    for (language, first, middle_first, middle_last, last) in
        [("en", "7", "x", "y", "z")] {
        init_nav(language, mathml)?;
        for mode in ["Enhanced", "Simple", "Character"] {
            set_preference("NavMode", mode)?;
            set_navigation_node("plus", 0)?;
            for (command, expected) in [("ReadLineStart", middle_first), ("ReadLineEnd", middle_last),
                ("ReadStart", first), ("ReadEnd", last), ("ReadCurrent", "plus")] {
                let speech = do_navigate_command(command)?;
                let position = get_navigation_mathml_id()?;
                anyhow::ensure!(speech.contains(expected) && position == ("plus".to_string(), 0),
                    "{language}/{mode}/{command}: expected {expected:?}, heard {speech:?} at {position:?}");
            }
        }
    }
    return Ok(());
}

/// Move to the top or bottom of a matrix column without switching columns.
#[test]
fn matrix_column_endpoints() -> Result<()> {
    let mathml = "<math><mo>[</mo><mtable>
        <mtr><mtd><mn id='a'>1</mn></mtd><mtd><mn id='b'>2</mn></mtd></mtr>
        <mtr><mtd><mn id='c'>3</mn></mtd><mtd><mn id='d'>4</mn></mtd></mtr>
        </mtable><mo>]</mo></math>";
    for language in ["en"] {
        init_nav(language, mathml)?;
        for mode in ["Enhanced", "Simple", "Character"] {
            set_preference("NavMode", mode)?;
            set_navigation_node("b", 0)?;
            assert_move("MoveColumnEnd", "d", &[])?;
            assert_move("MoveColumnStart", "b", &[])?;
        }
    }
    return Ok(());
}

/// Ending a session returns navigation to the expression root, including through Escape.
#[test]
fn exit_and_unimplemented_read_to_key_are_safe() -> Result<()> {
    use libmathcat::interface::do_navigate_keypress;

    init_nav("en", "<math id='root'><mi id='child'>x</mi></math>")?;
    set_navigation_node("child", 0)?;
    assert!(do_navigate_keypress(0x24, true, true, false, false).is_err());
    assert_eq!(get_navigation_mathml_id()?, ("child".to_string(), 0));
    assert_eq!(do_navigate_command("Exit")?, "");
    assert_eq!(get_navigation_mathml_id()?, ("root".to_string(), 0));
    set_navigation_node("child", 0)?;
    assert_eq!(do_navigate_keypress(0x1b, false, false, false, false)?, "");
    assert_eq!(get_navigation_mathml_id()?, ("root".to_string(), 0));
    return Ok(());
}
