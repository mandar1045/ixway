variable "BUILDER_CONTEXT" {}
variable "RUNTIME_CONTEXT" {}
variable "PLATFORM" {}
variable "IMAGE" {}
variable "REVISION" {}
variable "VERSION" { default = "2026.12.2-local" }

target "base" {
  context = "."
  platforms = [PLATFORM]
}

target "candidate" {
  inherits = ["base"]
  dockerfile = "Dockerfile"
  target = "source"
  contexts = { wolfi-builder = BUILDER_CONTEXT, wolfi-runtime = RUNTIME_CONTEXT }
  args = {
    BUILD_TOOLS = "wolfi-builder"
    ARCHIVE_TOOLS = "wolfi-builder"
    RUNTIME_BASE_IMAGE = "wolfi-runtime"
    VERSION = VERSION
    REVISION = REVISION
  }
  attest = ["type=provenance,mode=max,version=v1", "type=sbom"]
  tags = [IMAGE]
}
