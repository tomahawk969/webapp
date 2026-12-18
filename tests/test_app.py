"""Checks the pipeline runs before it is allowed to build anything."""
import server


def test_render_contains_title():
    assert "<h1>webapp</h1>" in server.render()


def test_render_contains_version():
    assert "version:" in server.render()
