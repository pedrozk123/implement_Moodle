from pathlib import Path
import re

ROOT = Path(__file__).resolve().parent.parent
COMPUTE = ROOT / "terraform" / "modules" / "compute"


def test_sensitive_variables():
    content = (COMPUTE / "variables.tf").read_text(
        encoding="utf-8"
    )

    for name in ("db_password", "moodle_password"):
        block = re.search(
            rf'variable\s+"{name}"\s*\{{(.*?)\}}',
            content,
            re.DOTALL,
        )

        assert block is not None
        assert re.search(
            r"sensitive\s*=\s*true", block.group(1)
        )
        assert not re.search(
            r"\bdefault\s*=", block.group(1)
        )


def test_compute_outputs():
    content = (COMPUTE / "outputs.tf").read_text(
        encoding="utf-8"
    )

    for name in ("public_ip", "public_dns"):
        assert f'output "{name}"' in content


def test_user_data_template():
    content = (COMPUTE / "main.tf").read_text(
        encoding="utf-8"
    )

    assert re.search(
        r"user_data\s*=\s*templatefile\s*\(", content
    )


def test_no_hardcoded_example_passwords():
    example = ROOT / "docker" / ".env.example"
    passwords = []

    for line in example.read_text(encoding="utf-8").splitlines():
        if "=" in line and not line.startswith("#"):
            key, value = line.split("=", 1)

            if key.endswith("PASSWORD") and value.strip():
                passwords.append(value.strip().strip("'\""))

    for directory in ("terraform", "docker"):
        for path in (ROOT / directory).rglob("*"):
            if ".terraform" in path.parts:
                continue

            if path.is_file() and path.suffix in (".tf", ".sh"):
                content = path.read_text(encoding="utf-8")

                for password in passwords:
                    assert password not in content, (
                        f"Senha de exemplo encontrada em {path.name}"
                    )


def test_no_iam_creation():
    content = (COMPUTE / "main.tf").read_text(
        encoding="utf-8"
    )

    assert 'resource "aws_iam_role"' not in content
    assert 'resource "aws_iam_instance_profile"' not in content


def test_gitattributes():
    content = (ROOT / ".gitattributes").read_text(
        encoding="utf-8"
    )

    assert "*.sh text eol=lf" in content


def test_shell_scripts_use_lf():
    for directory in ("docker", "terraform", "scripts"):
        for path in (ROOT / directory).rglob("*.sh"):
            if ".terraform" in path.parts:
                continue

            assert b"\r" not in path.read_bytes(), (
                f"Arquivo com CRLF: {path.name}"
            )