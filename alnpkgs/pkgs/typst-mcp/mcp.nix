{
  buildPythonPackage,
  callPackage,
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
  inherit ((callPackage ../../_sources/generated.nix { }).mcp) pname version src;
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
