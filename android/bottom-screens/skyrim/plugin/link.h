// Carries the SkyrimDS line protocol either over loopback TCP or, where the game has no network, over two
// shared files in <game folder>/SkyrimDS. Each side writes only its own file: a header page, then a ring.
namespace Link {
constexpr uint32_t kMagic = 0x314B4C46;
constexpr DWORD kHeaderBytes = 4096;
constexpr uint32_t kGameRing = 1u << 20;
constexpr uint32_t kAppRing = 1u << 16;
constexpr ULONGLONG kPeerTimeoutMs = 6000;
constexpr ULONGLONG kBeatMs = 500;

struct Header {
    uint32_t magic = 0, session = 0, peer = 0, written = 0, read = 0, beat = 0, check = 0;
    uint32_t Sum() const { return magic ^ (session * 3) ^ (peer * 5) ^ (written * 7) ^ (read * 11) ^ (beat * 13); }
};
static_assert(sizeof(Header) == 28);

std::string GameDirectory() {
    char path[MAX_PATH]{};
    const DWORD length = GetModuleFileNameA(nullptr, path, MAX_PATH);
    if (length == 0 || length >= MAX_PATH) return {};
    const std::string text(path);
    const size_t slash = text.find_last_of("\\/");
    return slash == std::string::npos ? std::string{} : text.substr(0, slash);
}

struct Winsock {
    decltype(&::WSAStartup) startup;
    decltype(&::socket) open;
    decltype(&::closesocket) close;
    decltype(&::connect) connect;
    decltype(&::setsockopt) option;
    decltype(&::send) send;
    decltype(&::recv) recv;
    decltype(&::select) select;
    bool ready = false;

    // Looked up at run time: some hosts of this plugin have no Winsock at all.
    void Load() {
        const HMODULE module = LoadLibraryA("WS2_32.dll");
        if (module == nullptr) return;
        const auto find = [&](auto& target, const char* name) {
            target = reinterpret_cast<std::remove_reference_t<decltype(target)>>(GetProcAddress(module, name));
            return target != nullptr;
        };
        WSADATA data{};
        ready = find(startup, "WSAStartup") && find(open, "socket") && find(close, "closesocket")
                && find(connect, "connect") && find(option, "setsockopt") && find(send, "send")
                && find(recv, "recv") && find(select, "select")
                && startup(MAKEWORD(2, 2), &data) == 0;
    }
};

class Channel {
public:
    explicit Channel(Winsock& winsock) : winsock_(winsock) {}
    ~Channel() { Close(); }
    Channel(const Channel&) = delete;
    Channel& operator=(const Channel&) = delete;

    bool Open(unsigned short port) { return OpenSocket(port) || OpenFiles(); }
    bool UsesFiles() const { return socket_ == INVALID_SOCKET; }

    bool Send(const char* data, size_t size) {
        return UsesFiles() ? SendFiles(data, size) : SendSocket(data, size);
    }

    // Returns the byte count, 0 when nothing arrived in time, or -1 when the companion is gone.
    int Receive(char* data, int size, int waitMs) {
        return UsesFiles() ? ReceiveFiles(data, size, waitMs) : ReceiveSocket(data, size, waitMs);
    }

    void Close() {
        if (socket_ != INVALID_SOCKET) winsock_.close(socket_);
        socket_ = INVALID_SOCKET;
        if (game_ != INVALID_HANDLE_VALUE) CloseHandle(game_);
        if (app_ != INVALID_HANDLE_VALUE) CloseHandle(app_);
        game_ = app_ = INVALID_HANDLE_VALUE;
    }

private:
    bool OpenSocket(unsigned short port) {
        if (!winsock_.ready) return false;
        const SOCKET opened = winsock_.open(AF_INET, SOCK_STREAM, IPPROTO_TCP);
        if (opened == INVALID_SOCKET) return false;
        const int noDelay = 1;
        winsock_.option(opened, IPPROTO_TCP, TCP_NODELAY, reinterpret_cast<const char*>(&noDelay), sizeof(noDelay));
        sockaddr_in address{};
        address.sin_family = AF_INET;
        address.sin_port = static_cast<u_short>((port >> 8) | (port << 8));
        address.sin_addr.s_addr = 0x0100007F;
        if (winsock_.connect(opened, reinterpret_cast<const sockaddr*>(&address), sizeof(address)) != 0) {
            winsock_.close(opened);
            return false;
        }
        socket_ = opened;
        return true;
    }

    bool SendSocket(const char* data, size_t size) {
        while (size != 0) {
            const int sent = winsock_.send(socket_, data, static_cast<int>(size), 0);
            if (sent <= 0) return false;
            data += sent;
            size -= static_cast<size_t>(sent);
        }
        return true;
    }

    int ReceiveSocket(char* data, int size, int waitMs) {
        fd_set readable;
        readable.fd_count = 1;
        readable.fd_array[0] = socket_;
        timeval wait{waitMs / 1000, (waitMs % 1000) * 1000};
        const int ready = winsock_.select(0, &readable, nullptr, nullptr, &wait);
        if (ready < 0) return -1;
        if (ready == 0) return 0;
        const int received = winsock_.recv(socket_, data, size, 0);
        return received > 0 ? received : -1;
    }

    static HANDLE OpenShared(const std::string& path, DWORD access) {
        return CreateFileA(path.c_str(), access, FILE_SHARE_READ | FILE_SHARE_WRITE, nullptr,
                           OPEN_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
    }

    static bool ReadAt(HANDLE file, DWORD offset, void* data, DWORD size) {
        DWORD done = 0;
        return SetFilePointer(file, static_cast<LONG>(offset), nullptr, FILE_BEGIN) == offset
                && ReadFile(file, data, size, &done, nullptr) && done == size;
    }

    static bool WriteAt(HANDLE file, DWORD offset, const void* data, DWORD size) {
        DWORD done = 0;
        return SetFilePointer(file, static_cast<LONG>(offset), nullptr, FILE_BEGIN) == offset
                && WriteFile(file, data, size, &done, nullptr) && done == size;
    }

    bool ReadPeer() {
        Header next;
        if (!ReadAt(app_, 0, &next, sizeof(next)) || next.magic != kMagic || next.check != next.Sum()) return false;
        if (next.beat != peer_.beat || next.session != peer_.session) peerSeenAt_ = GetTickCount64();
        peer_ = next;
        return true;
    }

    bool Publish() {
        ++own_.beat;
        own_.check = own_.Sum();
        publishedAt_ = GetTickCount64();
        return WriteAt(game_, 0, &own_, sizeof(own_));
    }

    // A header caught halfway through a write fails its check and is read again on the next poll.
    bool Alive() {
        const ULONGLONG now = GetTickCount64();
        if (now - publishedAt_ >= kBeatMs && !Publish()) return false;
        if (ReadPeer() && (peer_.session != own_.peer || peer_.peer != own_.session)) return false;
        // Not "now": the peer may have been seen after it, and the unsigned difference would wrap.
        return GetTickCount64() - peerSeenAt_ < kPeerTimeoutMs;
    }

    bool OpenFiles() {
        const std::string game = GameDirectory();
        if (game.empty()) return false;
        const std::string folder = game + "\\SkyrimDS";
        CreateDirectoryA(folder.c_str(), nullptr);
        app_ = OpenShared(folder + "\\app.link", GENERIC_READ);
        if (app_ == INVALID_HANDLE_VALUE || !ReadPeer()) return Fail();
        const uint32_t firstBeat = peer_.beat;
        Sleep(700);
        if (!ReadPeer() || peer_.beat == firstBeat) return Fail();
        game_ = OpenShared(folder + "\\game.link", GENERIC_READ | GENERIC_WRITE);
        if (game_ == INVALID_HANDLE_VALUE) return Fail();
        const char end = 0;
        if (!WriteAt(game_, kHeaderBytes + kGameRing - 1, &end, 1)) return Fail();
        own_ = {};
        own_.magic = kMagic;
        own_.session = static_cast<uint32_t>(GetTickCount64()) | 1u;
        own_.peer = peer_.session;
        const uint32_t appSession = peer_.session;
        const ULONGLONG started = GetTickCount64();
        if (!Publish()) return Fail();
        while (GetTickCount64() - started < 3000) {
            if (ReadPeer() && peer_.session == appSession && peer_.peer == own_.session) return true;
            Sleep(20);
        }
        return Fail();
    }

    bool Fail() {
        Close();
        return false;
    }

    bool SendFiles(const char* data, size_t size) {
        while (size != 0) {
            const uint32_t space = kGameRing - (own_.written - peer_.read);
            if (space == 0) {
                Sleep(5);
                if (!Alive()) return false;
                continue;
            }
            const uint32_t at = own_.written % kGameRing;
            const uint32_t part = static_cast<uint32_t>((std::min)(size,
                    static_cast<size_t>((std::min)(space, kGameRing - at))));
            if (!WriteAt(game_, kHeaderBytes + at, data, part)) return false;
            own_.written += part;
            if (!Publish()) return false;
            data += part;
            size -= part;
        }
        return true;
    }

    int ReceiveFiles(char* data, int size, int waitMs) {
        const ULONGLONG started = GetTickCount64();
        for (;;) {
            if (!Alive()) return -1;
            const uint32_t waiting = peer_.written - own_.read;
            if (waiting > kAppRing) return -1;
            if (waiting != 0) {
                const uint32_t at = own_.read % kAppRing;
                const uint32_t part = (std::min)({waiting, kAppRing - at, static_cast<uint32_t>(size)});
                if (!ReadAt(app_, kHeaderBytes + at, data, part)) return -1;
                own_.read += part;
                return Publish() ? static_cast<int>(part) : -1;
            }
            if (GetTickCount64() - started >= static_cast<ULONGLONG>(waitMs)) return 0;
            Sleep(10);
        }
    }

    Winsock& winsock_;
    SOCKET socket_ = INVALID_SOCKET;
    HANDLE game_ = INVALID_HANDLE_VALUE;
    HANDLE app_ = INVALID_HANDLE_VALUE;
    Header own_, peer_;
    ULONGLONG peerSeenAt_ = 0;
    ULONGLONG publishedAt_ = 0;
};
}  // namespace Link
