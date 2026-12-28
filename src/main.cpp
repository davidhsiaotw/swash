// Step 1 placeholder: verifies the toolchain (vk::raii + Vulkan 1.4 loader). Replaced by the real renderer entry point in Step 2.
#include <charconv>
#include <cstdint>
#include <cstdlib>
#include <exception>
#include <format>
#include <iostream>
#include <optional>
#include <span>
#include <string_view>

#include <vulkan/vulkan_raii.hpp>

namespace {

/** @brief Parsed command-line options. */
struct Options {
  /** @brief Frames to render before exiting; 0 runs until the window closes. */
  std::uint32_t frames{};
};

/**
 * @brief Parses the command line (`[--frames N]`, N > 0).
 * @param args argv as a span; args[0] is the program name.
 * @return The parsed options, or std::nullopt on any unknown or invalid
 *         argument.
 */
[[nodiscard]] std::optional<Options> parseArgs(std::span<char *const> args) {
  Options options{};
  for (std::size_t i = 1; i < args.size(); ++i) {
    const std::string_view arg{args[i]};
    if (arg == "--frames" && i + 1 < args.size()) {
      const std::string_view value{args[++i]};
      std::uint32_t n{};
      const auto [ptr, ec] =
          std::from_chars(value.data(), value.data() + value.size(), n);
      if (ec != std::errc{} || ptr != value.data() + value.size() || n == 0) {
        return std::nullopt;
      }
      options.frames = n;
    } else {
      return std::nullopt;
    }
  }
  return options;
}

} // namespace

int main(int argc, char **argv) {
  const std::span<char *const> args{argv, static_cast<std::size_t>(argc)};
  const std::optional<Options> options{parseArgs(args)};
  if (!options) {
    std::cerr << std::format("usage: {} [--frames N]   (N > 0)\n", args[0]);
    return EXIT_FAILURE;
  }

  try {
    const vk::raii::Context context{};
    const std::uint32_t version{context.enumerateInstanceVersion()};
    std::cout << std::format("Vulkan loader {}.{}.{} (frames={})\n",
                             VK_API_VERSION_MAJOR(version),
                             VK_API_VERSION_MINOR(version),
                             VK_API_VERSION_PATCH(version), options->frames);
    if (version < VK_API_VERSION_1_4) {
      std::cerr << "error: Vulkan 1.4 loader required\n";
      return EXIT_FAILURE;
    }
  } catch (const std::exception &e) {
    std::cerr << std::format("fatal: {}\n", e.what());
    return EXIT_FAILURE;
  }
  return EXIT_SUCCESS;
}
