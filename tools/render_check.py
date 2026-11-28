"""Render every ChainVibe route and capture what a user actually sees.

Flutter web paints into a canvas, so a DOM assertion proves nothing. The only
honest check is a screenshot plus a console-error capture.

Routes are visited by URL rather than by clicking: that exercises the deep-link
router (the thing a shared link depends on) and avoids fighting Flutter's
canvas hit-testing from outside the engine.
"""
import asyncio
import sys

from playwright.async_api import async_playwright

BASE = "http://localhost:8099"
OUT = "/workspace/chainvibe/build/shots"

ROUTES = [
    ("01_welcome", "/"),
    ("02_feed", "/feed"),
    ("03_explore", "/explore"),
    ("04_create", "/create"),
    ("05_activity", "/activity"),
    ("06_profile", "/profile"),
    ("07_spark_detail", "/spark/s1"),
]


async def main() -> int:
    errors: list[str] = []
    async with async_playwright() as p:
        browser = await p.chromium.launch(args=["--no-sandbox"])
        page = await browser.new_page(viewport={"width": 430, "height": 932})

        page.on("console", lambda m: errors.append(f"console.{m.type}: {m.text}")
                if m.type == "error" else None)
        page.on("pageerror", lambda e: errors.append(f"pageerror: {e}"))

        for name, route in ROUTES:
            await page.goto(f"{BASE}{route}", wait_until="networkidle",
                            timeout=90_000)
            # Flutter boots its engine per navigation; give it time to paint.
            await page.wait_for_timeout(5000)
            await page.screenshot(path=f"{OUT}/{name}.png")
            print(f"  {route:20s} -> {name}.png")

        await browser.close()

    print(f"\nscreenshots -> {OUT}")
    # navigator.vibrate is blocked until a real user gesture; that is a browser
    # policy notice, not an app fault, so it is filtered out.
    real = [e for e in errors if "navigator.vibrate" not in e]
    if real:
        print(f"{len(real)} real console error(s):")
        for e in real[:15]:
            print("  " + e)
        return 1
    print("no real console errors")
    return 0


if __name__ == "__main__":
    sys.exit(asyncio.run(main()))
