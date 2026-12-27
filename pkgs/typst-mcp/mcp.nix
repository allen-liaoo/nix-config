{
  buildPythonPackage,
  lib,
  sources,
  setuptools,
  hatchling,

  uv-dynamic-versioning,
  anyio,
  httpx-sse,
  httpx,
  pydantic-settings,
  pydantic,
  python-multipart,
  sse-starlette,
  starlette,
  uvicorn,
}:

buildPythonPackage {
  pname = "mcp";
  # from the pinned sdist name, mcp-<version>.tar.gz
  version = lib.removeSuffix ".tar.gz" (lib.removePrefix "mcp-" (baseNameOf sources._meta.mcp.url));
  src = sources.mcp;
  # the sdist is stored without its .tar.gz name, so stdenv can't pick an unpacker from it
  unpackCmd = "tar -xzf $curSrc";
  pyproject = true;

  build-system = [
    setuptools
    hatchling
  ];

  dependencies = [
    uv-dynamic-versioning
    anyio
    httpx-sse
    httpx
    pydantic-settings
    pydantic
    python-multipart
    sse-starlette
    starlette
    uvicorn
  ];
}
