"""Verify the browser image against synthetic fixtures with no target traffic."""

import os
from pathlib import Path
from urllib.parse import urlsplit

from playwright.sync_api import expect, sync_playwright

BASE = "http://127.0.0.1:8000"
FIXTURES = Path(__file__).resolve().parents[2] / "backend/tests/fixtures"


def main():
    with sync_playwright() as playwright:
        browser = playwright.chromium.launch(executable_path=os.environ.get("CHROME_EXECUTABLE"))
        page = browser.new_page(accept_downloads=True)
        page.route("**/*", lambda route: route.continue_()
                   if urlsplit(route.request.url).netloc == "127.0.0.1:8000" else route.abort())
        page.goto(f"{BASE}/new")
        page.get_by_placeholder("My Web App").fill("Container smoke project")
        page.get_by_placeholder("https://example.com", exact=True).fill("https://example.invalid")
        page.get_by_role("button", name="Create Project").click()
        page.wait_for_url("**/projects/*")
        project_path = urlsplit(page.url).path
        project_id = project_path.rsplit("/", 1)[-1]

        page.goto(f"{BASE}{project_path}/import")
        with page.expect_response(lambda response: response.url.endswith("/import/openapi")) as upload:
            page.locator('input[type="file"]').nth(1).set_input_files(FIXTURES / "openapi_sample.yaml")
        assert upload.value.ok, upload.value.status
        with page.expect_response(lambda response: response.url.endswith("/import/burp")) as upload:
            page.locator('input[type="file"]').nth(0).set_input_files(FIXTURES / "burp_sample.xml")
        assert upload.value.ok, upload.value.status

        page.goto(f"{BASE}{project_path}/reports")
        page.get_by_role("button", name="Generate Report").click()
        with page.expect_download() as download:
            page.get_by_role("button", name="Download").click()
        assert download.value.suggested_filename == "report.md"
        assert "Container smoke project" in Path(download.value.path()).read_text()

        page.goto(f"{BASE}{project_path}/crawl")
        expect(page.get_by_text("Active crawling is available in the desktop app.", exact=False)).to_be_visible()
        page.goto(f"{BASE}/settings")
        for label in ("Light", "Dark", "System"):
            page.get_by_role("button", name=label, exact=False).first.click()
            assert page.evaluate("localStorage.getItem('attackgraph-theme')") == label.lower()

        browser.close()
        print(project_id)


if __name__ == "__main__":
    main()
