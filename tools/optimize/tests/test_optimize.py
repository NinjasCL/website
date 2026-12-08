import io
import json
import sys
import tempfile
import unittest
from contextlib import redirect_stdout
from pathlib import Path

from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import optimize  # noqa: E402


def encoded_image(image_format: str, size=(24, 12), color=(120, 80, 40)) -> bytes:
    image = Image.new("RGB", size, color)
    buffer = io.BytesIO()
    if image_format == "PNG":
        image.save(buffer, format=image_format, compress_level=0)
    else:
        image.save(buffer, format=image_format)
    return buffer.getvalue()


def animated_gif() -> bytes:
    frames = [
        Image.new("RGB", (16, 16), color)
        for color in ((255, 0, 0), (0, 0, 255))
    ]
    buffer = io.BytesIO()
    frames[0].save(
        buffer,
        format="GIF",
        save_all=True,
        append_images=frames[1:],
        duration=[100, 200],
        loop=0,
    )
    return buffer.getvalue()


class OptimizerTestCase(unittest.TestCase):
    def setUp(self) -> None:
        self.temporary = tempfile.TemporaryDirectory()
        self.root = Path(self.temporary.name)
        (self.root / "blog").mkdir()
        logo = self.root / "static" / "img" / "Ninjas.png"
        logo.parent.mkdir(parents=True)
        logo.write_bytes(encoded_image("PNG"))
        (self.root / "website-manifest.json").write_text(
            json.dumps(optimize.new_manifest()), encoding="utf-8"
        )

    def tearDown(self) -> None:
        self.temporary.cleanup()

    def write_post(
        self, slug: str, featured: str, body: str = "", date: str | None = None
    ) -> Path:
        directory = self.root / "blog" / slug
        directory.mkdir(parents=True, exist_ok=True)
        post = directory / "index.djot"
        dated = f"date: {date}\n" if date is not None else ""
        post.write_text(
            "---\n"
            f"featured_image: {featured}\n"
            + dated
            + "---\n\n"
            + body
            + "\n",
            encoding="utf-8",
        )
        return post

    def test_every_supported_format_optimizes_and_reopens(self) -> None:
        samples = {
            "PNG": encoded_image("PNG"),
            "JPEG": encoded_image("JPEG"),
            "WEBP": encoded_image("WEBP"),
            "AVIF": encoded_image("AVIF"),
            "GIF": animated_gif(),
        }
        for image_format, source in samples.items():
            with self.subTest(image_format=image_format):
                optimized = optimize.optimize_image_bytes(source, image_format)
                with Image.open(io.BytesIO(optimized)) as image:
                    self.assertEqual(image.format, image_format)
                if image_format == "GIF":
                    with Image.open(io.BytesIO(optimized)) as image:
                        self.assertEqual(getattr(image, "n_frames", 1), 2)

    def test_manifest_records_first_run_and_skips_the_second(self) -> None:
        image = self.root / "blog" / "slug" / "cover.png"
        image.parent.mkdir(parents=True)
        original = encoded_image("PNG")
        image.write_bytes(original)

        first = optimize.run(self.root)
        self.assertGreaterEqual(first.optimized, 1)
        optimized = image.read_bytes()
        self.assertNotEqual(optimized, original)

        manifest = optimize.load_manifest(self.root / "website-manifest.json")
        self.assertEqual(manifest["images"]["blog/slug/cover.png"], optimize.sha256_bytes(optimized))

        second = optimize.run(self.root)
        self.assertEqual(second.optimized, 0)
        self.assertGreaterEqual(second.skipped, 1)
        self.assertEqual(image.read_bytes(), optimized)
        self.assertEqual(
            optimize.load_manifest(self.root / "website-manifest.json"), manifest
        )

    def test_post_dates_survive_manifest_rewrite(self) -> None:
        manifest_path = self.root / "website-manifest.json"
        manifest = optimize.load_manifest(manifest_path)
        posts = {"newest": "2026-11-16T03:00:00Z", "older": "2026-01-01T00:00:00Z"}
        manifest["posts"] = posts
        manifest["latest_post"] = {"slug": "newest", "date": posts["newest"]}
        optimize.save_manifest(manifest_path, manifest)

        image = self.root / "blog" / "slug" / "cover.png"
        image.parent.mkdir(parents=True)
        image.write_bytes(encoded_image("PNG"))
        optimize.run(self.root)

        saved = optimize.load_manifest(manifest_path)
        self.assertEqual(saved["posts"], posts)
        self.assertEqual(
            saved["latest_post"], {"slug": "newest", "date": posts["newest"]}
        )
        self.assertEqual(list(saved["posts"]), ["newest", "older"])

    def test_cover_derivative_is_1280x720_and_center_focused(self) -> None:
        image = Image.new("RGB", (200, 100), (255, 255, 255))
        ImageDraw.Draw(image).rectangle((95, 45, 105, 55), fill=(0, 0, 0))
        buffer = io.BytesIO()
        image.save(buffer, format="PNG", compress_level=0)

        cover = optimize.render_cover_bytes(buffer.getvalue(), "PNG")
        with Image.open(io.BytesIO(cover)) as rendered:
            self.assertEqual(rendered.size, (1280, 720))
            self.assertEqual(rendered.getpixel((640, 360)), (0, 0, 0))

    def test_svg_cover_is_rasterized_to_png(self) -> None:
        svg = (
            '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100">'
            '<rect width="100" height="100" fill="#ff0000"/></svg>'
        )
        cover = optimize.render_cover_bytes(svg.encode("utf-8"), "SVG")
        with Image.open(io.BytesIO(cover)) as rendered:
            self.assertEqual(rendered.format, "PNG")
            self.assertEqual(rendered.size, (1280, 720))
            self.assertEqual(rendered.convert("RGB").getpixel((640, 360)), (255, 0, 0))

    def test_opengraph_derivative_is_1200x630_and_center_focused(self) -> None:
        image = Image.new("RGB", (200, 100), (255, 255, 255))
        ImageDraw.Draw(image).rectangle((95, 45, 105, 55), fill=(0, 0, 0))
        buffer = io.BytesIO()
        image.save(buffer, format="PNG", compress_level=0)

        derivative = optimize.render_opengraph_bytes(buffer.getvalue(), "PNG")
        with Image.open(io.BytesIO(derivative)) as rendered:
            self.assertEqual(rendered.size, optimize.OPENGRAPH_SIZE)
            self.assertEqual(rendered.getpixel((600, 315)), (0, 0, 0))

    def test_opengraph_derivative_fills_a_small_original(self) -> None:
        derivative = optimize.render_opengraph_bytes(
            encoded_image("PNG", size=(24, 12)), "PNG"
        )
        with Image.open(io.BytesIO(derivative)) as rendered:
            self.assertEqual(rendered.size, optimize.OPENGRAPH_SIZE)

    def test_svg_opengraph_derivative_is_rasterized_to_png(self) -> None:
        svg = (
            '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100">'
            '<rect width="100" height="100" fill="#ff0000"/></svg>'
        )
        derivative = optimize.render_opengraph_bytes(svg.encode("utf-8"), "SVG")
        with Image.open(io.BytesIO(derivative)) as rendered:
            self.assertEqual(rendered.format, "PNG")
            self.assertEqual(rendered.size, optimize.OPENGRAPH_SIZE)
            self.assertEqual(
                rendered.convert("RGB").getpixel((600, 315)), (255, 0, 0)
            )

    def test_opengraph_derivative_path_names_the_fixed_file(self) -> None:
        self.assertEqual(
            optimize.opengraph_derivative_path(Path("blog/story/cover.jpg")),
            Path("blog/story/opengraph-1200x630.jpg"),
        )
        self.assertEqual(
            optimize.opengraph_derivative_path(Path("blog/story/diagram.svg")),
            Path("blog/story/opengraph-1200x630.png"),
        )

    def test_cover_command_renders_an_explicit_derivative(self) -> None:
        original = self.root / "blog" / "story" / "featured.jpg"
        original.parent.mkdir(parents=True)
        original.write_bytes(encoded_image("JPEG", size=(64, 48)))
        derivative = original.with_name("cover-1280x720.jpg")

        output = io.StringIO()
        with redirect_stdout(output):
            code = optimize.cover_command([str(original), str(derivative)])

        self.assertEqual(code, 0)
        with Image.open(derivative) as rendered:
            self.assertEqual(rendered.size, optimize.COVER_SIZE)
        self.assertIn("cover-1280x720.jpg", output.getvalue())

    def test_cover_command_defaults_to_the_conventional_derivative(self) -> None:
        original = self.root / "blog" / "story" / "cover.png"
        original.parent.mkdir(parents=True)
        original.write_bytes(encoded_image("PNG", size=(64, 48)))

        optimize.cover_command([str(original)])

        with Image.open(original.with_name("cover-1280x720.png")) as rendered:
            self.assertEqual(rendered.size, optimize.COVER_SIZE)

    def test_cover_command_rejects_unsupported_images(self) -> None:
        original = self.root / "blog" / "story" / "notes.txt"
        original.parent.mkdir(parents=True)
        original.write_bytes(b"not an image")

        with self.assertRaises(ValueError):
            optimize.cover_command([str(original)])

    def test_opengraph_command_renders_an_explicit_derivative(self) -> None:
        original = self.root / "blog" / "story" / "featured.jpg"
        original.parent.mkdir(parents=True)
        original.write_bytes(encoded_image("JPEG", size=(64, 48)))
        derivative = original.with_name("opengraph-1200x630.jpg")

        output = io.StringIO()
        with redirect_stdout(output):
            code = optimize.opengraph_command([str(original), str(derivative)])

        self.assertEqual(code, 0)
        with Image.open(derivative) as rendered:
            self.assertEqual(rendered.size, optimize.OPENGRAPH_SIZE)
        self.assertIn("opengraph-1200x630.jpg", output.getvalue())

    def test_opengraph_command_defaults_to_the_conventional_derivative(self) -> None:
        original = self.root / "blog" / "story" / "cover.png"
        original.parent.mkdir(parents=True)
        original.write_bytes(encoded_image("PNG", size=(64, 48)))

        output = io.StringIO()
        with redirect_stdout(output):
            code = optimize.opengraph_command([str(original)])

        self.assertEqual(code, 0)
        with Image.open(original.with_name("opengraph-1200x630.png")) as rendered:
            self.assertEqual(rendered.size, optimize.OPENGRAPH_SIZE)

    def test_opengraph_command_rejects_unsupported_images(self) -> None:
        original = self.root / "blog" / "story" / "notes.txt"
        original.parent.mkdir(parents=True)
        original.write_bytes(b"not an image")

        with self.assertRaises(ValueError):
            optimize.opengraph_command([str(original)])

    def test_resize_command_shrinks_to_the_target_width(self) -> None:
        original = self.root / "blog" / "story" / "featured.jpg"
        original.parent.mkdir(parents=True)
        original.write_bytes(encoded_image("JPEG", size=(128, 64)))

        output = io.StringIO()
        with redirect_stdout(output):
            code = optimize.resize_command([str(original), "64"])

        self.assertEqual(code, 0)
        derivative = original.with_name("featured-64x32.jpg")
        with Image.open(derivative) as rendered:
            self.assertEqual(rendered.size, (64, 32))
        self.assertIn("featured-64x32.jpg", output.getvalue())

    def test_resize_command_never_upscales(self) -> None:
        original = self.root / "blog" / "story" / "featured.png"
        original.parent.mkdir(parents=True)
        source_bytes = encoded_image("PNG", size=(64, 48))
        original.write_bytes(source_bytes)

        output = io.StringIO()
        with redirect_stdout(output):
            optimize.resize_command([str(original), "1280"])

        derivative = original.with_name("featured-64x48.png")
        self.assertEqual(derivative.read_bytes(), source_bytes)
        with Image.open(derivative) as rendered:
            self.assertEqual(rendered.size, (64, 48))

    def test_resize_command_writes_the_name_prefix(self) -> None:
        original = self.root / "blog" / "story" / "download.jpg"
        original.parent.mkdir(parents=True)
        original.write_bytes(encoded_image("JPEG", size=(128, 64)))

        prefix = original.with_name("featured")
        output = io.StringIO()
        with redirect_stdout(output):
            code = optimize.resize_command(
                [str(original), "64", "--name-prefix", str(prefix)]
            )

        self.assertEqual(code, 0)
        with Image.open(original.with_name("featured-64x32.jpg")) as rendered:
            self.assertEqual(rendered.size, (64, 32))
        self.assertIn("featured-64x32.jpg", output.getvalue())

    def test_resize_keeps_gif_animation_and_bytes(self) -> None:
        source_bytes = animated_gif()

        resized_bytes, width, height = optimize.render_resize_bytes(
            source_bytes, "GIF", 8
        )

        self.assertEqual((width, height), (16, 16))
        self.assertEqual(resized_bytes, source_bytes)

    def test_resize_of_svg_reports_its_intrinsic_size(self) -> None:
        svg = (
            '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 200 100">'
            '<rect width="200" height="100" fill="#00ff00"/></svg>'
        )

        resized_bytes, width, height = optimize.render_resize_bytes(
            svg.encode("utf-8"), "SVG", 1280
        )

        self.assertEqual((width, height), (200, 100))
        self.assertEqual(resized_bytes, svg.encode("utf-8"))

    def test_remote_references_are_localized_once(self) -> None:
        cover_url = "https://example.org/pictures/cover.png"
        inline_url = "https://example.org/pictures/diagram.png"
        post = self.write_post(
            "story",
            cover_url,
            "![Diagram](" + inline_url + ")",
        )
        calls: list[str] = []

        def downloader(url: str) -> bytes:
            calls.append(url)
            return encoded_image("PNG")

        manifest = optimize.new_manifest()
        context = optimize.Context(self.root, manifest, False, downloader)
        optimize.localize_references(context)

        text = post.read_text(encoding="utf-8")
        self.assertIn("featured_image: /blog/story/cover.png", text)
        self.assertIn("![Diagram](diagram.png)", text)
        self.assertEqual(sorted(calls), sorted([cover_url, inline_url]))
        self.assertTrue((self.root / "blog" / "story" / "cover.png").is_file())
        self.assertTrue((self.root / "blog" / "story" / "diagram.png").is_file())

        def forbidden(_url: str) -> bytes:
            self.fail("a localized image was downloaded again")

        second = optimize.Context(self.root, manifest, False, forbidden)
        optimize.localize_references(second)
        self.assertEqual(post.read_text(encoding="utf-8"), text)

    def test_welcome_logo_is_copied_without_touching_static(self) -> None:
        source = self.root / "static" / "img" / "Ninjas.png"
        original = source.read_bytes()
        post = self.write_post(optimize.WELCOME_SLUG, "/img/Ninjas.png")

        def forbidden(_url: str) -> bytes:
            self.fail("the copied logo should not be downloaded")

        context = optimize.Context(
            self.root, optimize.new_manifest(), False, forbidden
        )
        optimize.copy_welcome_logo(context)

        copied = self.root / "blog" / optimize.WELCOME_SLUG / "Ninjas.png"
        self.assertEqual(copied.read_bytes(), original)
        self.assertEqual(source.read_bytes(), original)
        self.assertIn(
            f"featured_image: /blog/{optimize.WELCOME_SLUG}/Ninjas.png",
            post.read_text(encoding="utf-8"),
        )

    def test_check_reports_pending_work_without_writing(self) -> None:
        image = self.root / "blog" / "slug" / "cover.png"
        image.parent.mkdir(parents=True)
        original = encoded_image("PNG")
        image.write_bytes(original)
        manifest_path = self.root / "website-manifest.json"
        before = manifest_path.read_text(encoding="utf-8")

        stats = optimize.run(self.root, check_only=True)
        self.assertGreater(stats.pending, 0)
        self.assertEqual(image.read_bytes(), original)
        self.assertEqual(manifest_path.read_text(encoding="utf-8"), before)

        output = io.StringIO()
        with redirect_stdout(output):
            code = optimize.main(["--root", str(self.root), "--check"])
        self.assertEqual(code, 1)
        self.assertIn("Pending work:", output.getvalue())

        output = io.StringIO()
        with redirect_stdout(output):
            code = optimize.main(["--root", str(self.root), "--dry-run"])
        self.assertEqual(code, 0)
        self.assertIn("Would process:", output.getvalue())

    def test_full_run_creates_local_cover_derivative(self) -> None:
        source = encoded_image("PNG")
        (self.root / "blog" / "story" / "cover.png").parent.mkdir(parents=True)
        (self.root / "blog" / "story" / "cover.png").write_bytes(source)
        post = self.write_post("story", "/blog/story/cover.png")

        optimize.run(self.root)
        text = post.read_text(encoding="utf-8")
        self.assertIn(
            "featured_image: /blog/story/cover-1280x720.png", text
        )
        derivative = self.root / "blog" / "story" / "cover-1280x720.png"
        with Image.open(derivative) as image:
            self.assertEqual(image.size, (1280, 720))
        manifest = optimize.load_manifest(self.root / "website-manifest.json")
        self.assertEqual(
            manifest["covers"]["blog/story/cover.png"],
            "blog/story/cover-1280x720.png",
        )

    def test_full_run_creates_opengraph_derivative(self) -> None:
        source = encoded_image("PNG")
        (self.root / "blog" / "story").mkdir(parents=True)
        (self.root / "blog" / "story" / "cover.png").write_bytes(source)
        post = self.write_post("story", "/blog/story/cover.png")

        optimize.run(self.root)

        derivative = self.root / "blog" / "story" / "opengraph-1200x630.png"
        with Image.open(derivative) as image:
            self.assertEqual(image.size, optimize.OPENGRAPH_SIZE)
        manifest = optimize.load_manifest(self.root / "website-manifest.json")
        self.assertEqual(
            manifest["opengraph"]["blog/story/cover-1280x720.png"],
            "blog/story/opengraph-1200x630.png",
        )

    def test_opengraph_second_run_skips(self) -> None:
        (self.root / "blog" / "story").mkdir(parents=True)
        (self.root / "blog" / "story" / "cover.png").write_bytes(encoded_image("PNG"))
        self.write_post("story", "/blog/story/cover.png")

        first = optimize.run(self.root)
        self.assertGreaterEqual(first.opengraphs, 1)
        derivative = self.root / "blog" / "story" / "opengraph-1200x630.png"
        rendered = derivative.read_bytes()

        second = optimize.run(self.root)
        self.assertEqual(second.opengraphs, 0)
        self.assertEqual(derivative.read_bytes(), rendered)

    def test_opengraph_re_renders_when_the_original_changes(self) -> None:
        (self.root / "blog" / "story").mkdir(parents=True)
        (self.root / "blog" / "story" / "cover.png").write_bytes(encoded_image("PNG"))
        self.write_post("story", "/blog/story/cover.png")

        optimize.run(self.root)
        derivative = self.root / "blog" / "story" / "opengraph-1200x630.png"
        rendered = derivative.read_bytes()

        (self.root / "blog" / "story" / "cover.png").write_bytes(
            encoded_image("PNG", color=(10, 200, 10))
        )
        third = optimize.run(self.root)

        self.assertGreaterEqual(third.opengraphs, 1)
        self.assertNotEqual(derivative.read_bytes(), rendered)

    def test_opengraph_falls_back_to_the_cover_when_no_original(self) -> None:
        cover = self.root / "blog" / "story" / "cover-1280x720.png"
        cover.parent.mkdir(parents=True)
        cover.write_bytes(optimize.render_cover_bytes(encoded_image("PNG"), "PNG"))
        self.write_post("story", "/blog/story/cover-1280x720.png")

        stats = optimize.run(self.root)

        self.assertGreaterEqual(stats.opengraphs, 1)
        derivative = self.root / "blog" / "story" / "opengraph-1200x630.png"
        with Image.open(derivative) as image:
            self.assertEqual(image.size, optimize.OPENGRAPH_SIZE)
        manifest = optimize.load_manifest(self.root / "website-manifest.json")
        self.assertEqual(
            manifest["opengraph"]["blog/story/cover-1280x720.png"],
            "blog/story/opengraph-1200x630.png",
        )

    def test_opengraph_post_mode_renders_one_post(self) -> None:
        for slug in ("first", "second"):
            (self.root / "blog" / slug).mkdir(parents=True)
            (self.root / "blog" / slug / "cover.png").write_bytes(encoded_image("PNG"))
            self.write_post(slug, f"/blog/{slug}/cover.png")

        output = io.StringIO()
        with redirect_stdout(output):
            code = optimize.opengraph_command(
                ["--post", "second", "--root", str(self.root)]
            )

        self.assertEqual(code, 0)
        self.assertTrue(
            (self.root / "blog" / "second" / "opengraph-1200x630.png").is_file()
        )
        self.assertFalse(
            (self.root / "blog" / "first" / "opengraph-1200x630.png").exists()
        )
        manifest = optimize.load_manifest(self.root / "website-manifest.json")
        self.assertEqual(
            manifest["opengraph"]["blog/second/cover-1280x720.png"],
            "blog/second/opengraph-1200x630.png",
        )

    def test_opengraph_post_mode_defaults_to_the_latest_post(self) -> None:
        dates = {
            "older": "2024-01-01 00:00:00 +00:00",
            "newest": "2026-12-07 10:55:47 +00:00",
        }
        for slug, date in dates.items():
            (self.root / "blog" / slug).mkdir(parents=True)
            (self.root / "blog" / slug / "cover.png").write_bytes(encoded_image("PNG"))
            self.write_post(slug, f"/blog/{slug}/cover.png", date=date)

        output = io.StringIO()
        with redirect_stdout(output):
            code = optimize.opengraph_command(["--root", str(self.root)])

        self.assertEqual(code, 0)
        self.assertIn("newest", output.getvalue())
        self.assertTrue(
            (self.root / "blog" / "newest" / "opengraph-1200x630.png").is_file()
        )
        self.assertFalse(
            (self.root / "blog" / "older" / "opengraph-1200x630.png").exists()
        )

    def test_opengraph_all_mode_renders_every_post(self) -> None:
        for slug in ("first", "second"):
            (self.root / "blog" / slug).mkdir(parents=True)
            (self.root / "blog" / slug / "cover.png").write_bytes(encoded_image("PNG"))
            self.write_post(slug, f"/blog/{slug}/cover.png")

        code = optimize.opengraph_command(["--all", "--root", str(self.root)])

        self.assertEqual(code, 0)
        for slug in ("first", "second"):
            self.assertTrue(
                (self.root / "blog" / slug / "opengraph-1200x630.png").is_file()
            )

    def test_opengraph_post_mode_rejects_an_unknown_post(self) -> None:
        (self.root / "blog" / "story").mkdir(parents=True)
        (self.root / "blog" / "story" / "cover.png").write_bytes(encoded_image("PNG"))
        self.write_post("story", "/blog/story/cover.png")

        with self.assertRaises(ValueError):
            optimize.opengraph_command(["--post", "missing", "--root", str(self.root)])
        self.assertFalse(
            (self.root / "blog" / "story" / "opengraph-1200x630.png").exists()
        )

    def test_ftp_cache_survives_an_optimization_run(self) -> None:
        manifest = optimize.new_manifest()
        manifest["ftp"]["files"]["index.html"] = "md5-of-last-upload"
        (self.root / "website-manifest.json").write_text(
            json.dumps(manifest, ensure_ascii=False), encoding="utf-8"
        )
        (self.root / "blog" / "slug").mkdir()
        (self.root / "blog" / "slug" / "cover.png").write_bytes(encoded_image("PNG"))

        optimize.run(self.root)

        saved = optimize.load_manifest(self.root / "website-manifest.json")
        self.assertEqual(saved["ftp"]["files"], {"index.html": "md5-of-last-upload"})


if __name__ == "__main__":
    unittest.main()
