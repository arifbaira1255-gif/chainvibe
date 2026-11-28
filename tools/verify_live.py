"""Verify the PUBLISHED ChainVibe build, not the local one.

A localhost screenshot proves the code compiles. This proves the thing the user
will actually open — the hosted URL — boots, paints, and has no missing assets.
"""
import asyncio
import sys

from playwright.async_api import async_playwright

URL = "https://static.teamily.ai/sites/01c026c7-3265-48db-b4cd-8f1fe63dc804/webpages/chainvibe/index.html"
OUT = "/workspace/chainvibe/build/shots"


async def main() -> int:
    errors: list[str] = []
    failed: list[str] = []

    async with async_playwright() as p:
        browser = await p.chromium.launch(args=["--no-sandbox"])
        page = await browser.new_page(viewport={"width": 430, "height": 932})

        page.on("console", lambda m: errors.append(f"{m.type}: {m.text}")
                if m.type == "error" else None)
        page.on("pageerror", lambda e: errors.append(f"pageerror: {e}"))
        page.on("requestfailed",
                lambda r: failed.append(f"{r.url} — {r.failure}"))

        resp = await page.goto(URL, wait_until="networkidle", timeout=120_000)
        print(f"HTTP {resp.status if resp else '?'}")
        await page.wait_for_timeout(9000)
        await page.screenshot(path=f"{OUT}/live_hosted.png")

        # Confirm the Flutter engine actually mounted, not just that HTML loaded.
        mounted = await page.evaluate(
            "() => !!document.querySelector('flutter-view, flt-glass-pane, canvas')"
        )
        print(f"flutter engine mounted: {mounted}")

        await browser.close()

    real = [e for e in errors if "navigator.vibrate" not in e]
    if failed:
        print(f"\n{len(failed)} failed request(s):")
        for f in failed[:10]:
            print("  " + f)
    if real:
        print(f"\n{len(real)} console error(s):")
        for e in real[:10]:
            print("  " + e)

    ok = mounted and not real and not failed
    print("\nRESULT:", "PASS" if ok else "FAIL")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(asyncio.run(main()))
