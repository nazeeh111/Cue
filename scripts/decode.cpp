// Offline compatibility harness. Only reads synthetic mono PCM segments from voices.py.
#include <sherpa-onnx/c-api/c-api.h>
#include <algorithm>
#include <chrono>
#include <cstdint>
#include <fstream>
#include <iostream>
#include <string>
#include <vector>

using Clock = std::chrono::steady_clock;
static double millis(Clock::time_point start) {
    return std::chrono::duration<double, std::milli>(Clock::now() - start).count();
}
static const char *z = "sherpa-onnx-streaming-zipformer-en-20M-2023-02-17/";
static const char *w = "sherpa-onnx-whisper-tiny.en/";

int main(int argc, char **argv) {
    if (argc < 3) return 2;
    const bool live = std::string(argv[1]) == "streaming";
    const auto begin = Clock::now();
    const SherpaOnnxOfflineRecognizer *batch = nullptr;
    const SherpaOnnxOnlineRecognizer *online = nullptr;
    if (live) {
        SherpaOnnxOnlineRecognizerConfig c{};
        c.feat_config = {16000,80};
        c.model_config.num_threads = 1;
        c.model_config.provider = "cpu";
        c.decoding_method = "greedy_search";
        std::string tokens = std::string(z)+"tokens.txt";
        std::string enc = std::string(z)+"encoder-epoch-99-avg-1.int8.onnx";
        std::string dec = std::string(z)+"decoder-epoch-99-avg-1.onnx";
        std::string join = std::string(z)+"joiner-epoch-99-avg-1.int8.onnx";
        c.model_config.tokens = tokens.c_str();
        c.model_config.transducer.encoder = enc.c_str();
        c.model_config.transducer.decoder = dec.c_str();
        c.model_config.transducer.joiner = join.c_str();
        online = SherpaOnnxCreateOnlineRecognizer(&c);
        if (!online) return 3;
    } else {
        SherpaOnnxOfflineRecognizerConfig c{};
        c.feat_config = {16000,80};
        c.model_config.num_threads = 1;
        c.model_config.provider = "cpu";
        c.decoding_method = "greedy_search";
        std::string tokens = std::string(w)+"tiny.en-tokens.txt";
        std::string enc = std::string(w)+"tiny.en-encoder.int8.onnx";
        std::string dec = std::string(w)+"tiny.en-decoder.int8.onnx";
        c.model_config.tokens = tokens.c_str();
        c.model_config.whisper.encoder = enc.c_str();
        c.model_config.whisper.decoder = dec.c_str();
        c.model_config.whisper.language = "en";
        c.model_config.whisper.task = "transcribe";
        batch = SherpaOnnxCreateOfflineRecognizer(&c);
        if (!batch) return 4;
    }
    std::cout << "load\t" << millis(begin) << std::endl;
    for (int k=2;k<argc;k++) {
        std::ifstream in(argv[k],std::ios::binary);
        if (!in) return 5;
        // Provide the same 500 ms pre-roll and 800 ms tail to the two recognizers.
        std::vector<float> pcm(8000,0.f);
        int16_t s;
        while (in.read(reinterpret_cast<char*>(&s),sizeof(s))) pcm.push_back(s / 32768.f);
        if (pcm.size() < 8800 || pcm.size() > 16000*60) return 6;
        pcm.resize(pcm.size()+12800,0.f);
        // Whisper accepts less than 30 seconds. The endurance fixture always
        // has several seconds of silence at its end. Never remove a sample
        // containing speech or noise to make a window fit.
        constexpr size_t batchLimit = 29 * 16000;
        if (!live && pcm.size() > batchLimit) {
            if (!std::all_of(pcm.begin()+batchLimit,pcm.end(),[](float x){ return x == 0.f; })) {
                std::cerr << "Batch window needs a shorter nonsilent input" << std::endl;
                return 9;
            }
            pcm.resize(batchLimit);
        }
        const auto start = Clock::now();
        std::string transcript;
        int updates = 0;
        double first = -1;
        if (live) {
            auto stream = SherpaOnnxCreateOnlineStream(online);
            if (!stream) return 7;
            constexpr size_t frames = 1280;
            for (size_t i=0;i<pcm.size();i+=frames) {
                const int n = static_cast<int>(std::min(frames,pcm.size()-i));
                SherpaOnnxOnlineStreamAcceptWaveform(stream,16000,pcm.data()+i,n);
                if (i+n == pcm.size()) SherpaOnnxOnlineStreamInputFinished(stream);
                while (SherpaOnnxIsOnlineStreamReady(online,stream)) {
                    SherpaOnnxDecodeOnlineStream(online,stream);
                    auto r = SherpaOnnxGetOnlineStreamResult(online,stream);
                    if (r && r->text && transcript != r->text) {
                        transcript = r->text;
                        ++updates;
                        if (first < 0) first = millis(start);
                    }
                    if (r) SherpaOnnxDestroyOnlineRecognizerResult(r);
                }
            }
            SherpaOnnxDestroyOnlineStream(stream);
        } else {
            auto stream = SherpaOnnxCreateOfflineStream(batch);
            if (!stream) return 8;
            SherpaOnnxAcceptWaveformOffline(stream,16000,pcm.data(),static_cast<int>(pcm.size()));
            SherpaOnnxDecodeOfflineStream(batch,stream);
            auto r = SherpaOnnxGetOfflineStreamResult(stream);
            if (r && r->text) { transcript = r->text; first = millis(start); updates = 1; }
            if (r) SherpaOnnxDestroyOfflineRecognizerResult(r);
            SherpaOnnxDestroyOfflineStream(stream);
        }
        std::replace(transcript.begin(),transcript.end(),'\n',' ');
        std::replace(transcript.begin(),transcript.end(),'\t',' ');
        std::cout << argv[k] << "\t" << millis(start) << "\t" << first << "\t" << updates << "\t" << transcript << std::endl;
    }
    if (online) SherpaOnnxDestroyOnlineRecognizer(online);
    if (batch) SherpaOnnxDestroyOfflineRecognizer(batch);
}
