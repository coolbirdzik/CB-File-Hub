"""Component tests for the native worker; does not launch the Flutter app.

python native/subtitles/test_worker.py --worker <exe> [--model <ggml-base.bin>]
    [--speech-sample <jfk.wav>] [--japanese-sample <ja.mp3>] [--ffmpeg <ffmpeg executable>]
"""
import argparse
import base64
import json
import math
from pathlib import Path
import struct
import subprocess
import sys
import tempfile
import time
import unittest
import wave

parser = argparse.ArgumentParser()
parser.add_argument('--worker', required=True, type=Path)
parser.add_argument('--model', type=Path)
parser.add_argument('--speech-sample', type=Path)
parser.add_argument('--japanese-sample', type=Path)
parser.add_argument('--ffmpeg', type=Path)
parser.add_argument('--vad-model', type=Path)
parser.add_argument('--gpu', action='store_true')
parser.add_argument('--test-gpu-startup', action='store_true')
args, remaining = parser.parse_known_args()


class WorkerTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix='subtitle-component-', dir=args.worker.parent)
        self.root = Path(self.temp.name)
        self.wav = self.root / 'phụ đề 測試.wav'
        with wave.open(str(self.wav), 'wb') as output:
            output.setparams((2, 2, 44100, 0, 'NONE', 'not compressed'))
            frames = bytearray()
            for i in range(44100 * 4):
                sample = 0 if i < 44100 * 2 else int(5000 * math.sin(i * math.tau * 440 / 44100))
                frames.extend(struct.pack('<hh', sample, sample))
            output.writeframes(frames)

    def tearDown(self):
        self.temp.cleanup()

    def run_worker(self, *requests):
        requests = [{'id': i + 1, **request} for i, request in enumerate(requests)]
        result = subprocess.run([str(args.worker.resolve())], input=''.join(json.dumps(r) + '\n' for r in requests),
                                capture_output=True, text=True, encoding='utf-8', timeout=180)
        self.assertEqual(result.returncode, 0, result.stderr[-2000:])
        events = [json.loads(line) for line in result.stdout.splitlines()]
        self.assertEqual(len(events), len(requests))
        self.assertEqual([e['id'] for e in events], list(range(1, len(events) + 1)))
        return events

    def test_resample_seek_and_unicode_source(self):
        first, second, rewind = self.run_worker(
            {'command': 'decode', 'source': str(self.wav), 'start_ms': 0, 'duration_ms': 1000},
            {'command': 'decode', 'source': str(self.wav), 'start_ms': 2500, 'duration_ms': 1000},
            {'command': 'decode', 'source': str(self.wav), 'start_ms': 0, 'duration_ms': 1000})
        self.assertEqual(first['samples'], 16000)
        self.assertEqual(first['rms'], 0)
        self.assertFalse(first['reused_input'])
        self.assertEqual(second['samples'], 16000)
        self.assertGreater(second['rms'], 0.1)
        self.assertTrue(second['reused_input'])
        self.assertTrue(rewind['reused_input'])
        self.assertEqual(rewind['samples'], 16000)
        self.assertEqual(rewind['rms'], 0)

    def decode(self, start_ms, duration_ms, source=None):
        return {'command': 'decode', 'source': str(source or self.wav), 'start_ms': start_ms,
                'duration_ms': duration_ms}

    def assert_same_audio(self, resumed, fresh, tolerance_samples=32):
        self.assertEqual(resumed['samples'], fresh['samples'])
        self.assertLessEqual(abs(resumed['first_audible'] - fresh['first_audible']), tolerance_samples)
        self.assertAlmostEqual(resumed['rms'], fresh['rms'], delta=max(0.002, fresh['rms'] * 0.02))

    def test_sequential_overlap_continues_without_seeking(self):
        # The tone starts at 2 s; the second chunk overlaps the first by 800 ms.
        first, resumed = self.run_worker(self.decode(0, 2600), self.decode(1800, 2000))
        (fresh,) = self.run_worker(self.decode(1800, 2000))
        self.assertFalse(first['resumed_read'])
        self.assertTrue(abs(first['first_audible'] - 32000) <= 32, first)
        self.assertTrue(resumed['resumed_read'])
        self.assertFalse(fresh['resumed_read'])
        self.assertTrue(abs(resumed['first_audible'] - 3200) <= 32, resumed)
        self.assert_same_audio(resumed, fresh)

    def test_batch_disk_scheduling_preserves_overlap_and_release(self):
        requests = [self.decode(0, 2600), self.decode(1800, 2000)]
        normal, continued = self.run_worker(*requests)
        first, resumed, released, playback = self.run_worker(
            *[dict(request, batch=True) for request in requests],
            {'command': 'release'}, requests[0])
        self.assert_same_audio(first, normal)
        self.assert_same_audio(resumed, continued)
        self.assertTrue(resumed['resumed_read'])
        self.assertTrue(released['released'])
        self.assertFalse(playback['reused_input'])
        self.assertFalse(playback.get('batch_disk', False))
        self.assert_same_audio(playback, normal)
        if sys.platform == 'win32':
            # A pooled reader can change mode while retaining its PCM overlap.
            plain, queued, plain_again = self.run_worker(
                requests[0], dict(requests[1], batch=True), requests[0])
            self.assertFalse(plain['batch_disk'])
            self.assertTrue(queued['resumed_read'])
            self.assertEqual(queued['batch_disk'], first['batch_disk'])
            self.assertFalse(plain_again['batch_disk'])
            self.assert_same_audio(queued, continued)

    def assert_batch_reads_match(self, media, starts):
        requests = [self.decode(start, 8800, media) for start in starts]
        plain = self.run_worker(*requests)
        queued = self.run_worker(*[dict(request, batch=True) for request in requests])
        self.assertFalse(plain[0].get('long_reads', False))
        if not queued[0].get('long_reads'):
            self.skipTest('Requires Windows and a rotating disk, or a helper built with CB_SUBTITLE_TEST_HOOKS=ON')
        for start, a, b in zip(starts, plain, queued):
            with self.subTest(media=media.name, start_ms=start):
                for key in ('samples', 'rms', 'first_audible', 'resumed_read', 'decoded_frames', 'skipped_packets'):
                    self.assertEqual(a[key], b[key], key)

    def test_batch_long_reads_match_the_plain_reader(self):
        # 85 MB, longer than the largest run kept in memory (32 MB), with a
        # different level every second so a misplaced block cannot go unseen.
        media = self.root / 'long.wav'
        with wave.open(str(media), 'wb') as output:
            output.setparams((2, 2, 44100, 0, 'NONE', 'not compressed'))
            for second in range(480):
                level = 1000 + second * 60
                output.writeframes(b''.join(struct.pack('<hh', v, v) for v in (level, -level)) * 22050)
        sequential = [max(0, i * 8000 - 800) for i in range(30)]
        self.assert_batch_reads_match(media, sequential + [400000, 3000, 471000, 475000, 479500, 600000, 0])

    @unittest.skipUnless(args.ffmpeg, 'Pass --ffmpeg to verify long reads around discarded video')
    def test_batch_long_reads_match_in_video_containers(self):
        for container in ('mp4', 'mkv'):
            self.assert_batch_reads_match(self.video_fixture(container), [0, 3000, 1500, 5500, 9000, 0])

    def test_request_inside_previous_pcm_reads_nothing_new(self):
        whole, inside, rewind = self.run_worker(
            self.decode(0, 4000), self.decode(1500, 1000), self.decode(0, 1000))
        self.assertAlmostEqual(whole['samples'], 64000, delta=64)
        self.assertTrue(inside['resumed_read'])
        self.assertEqual(inside['samples'], 16000)
        self.assertTrue(abs(inside['first_audible'] - 8000) <= 32, inside)
        # Only the latest request's PCM is kept; earlier audio seeks again.
        self.assertFalse(rewind['resumed_read'])
        self.assertEqual(rewind['samples'], 16000)
        self.assertEqual(rewind['rms'], 0)

    def test_end_of_stream_then_seek_and_continue(self):
        # Requests are at least 1 s long.
        tail, inside, past_end, rewind = self.run_worker(
            self.decode(2500, 2000), self.decode(2800, 1000), self.decode(3500, 1000), self.decode(0, 1000))
        self.assertAlmostEqual(tail['samples'], 24000, delta=64)  # Only 1.5 s remains.
        self.assertTrue(inside['resumed_read'])
        self.assertEqual(inside['samples'], 16000)
        # The drained decoder cannot continue; this request seeks instead.
        self.assertFalse(past_end['resumed_read'])
        self.assertAlmostEqual(past_end['samples'], 8000, delta=64)
        self.assertGreater(past_end['rms'], 0.1)
        self.assertFalse(rewind['resumed_read'])
        self.assertEqual(rewind['samples'], 16000)
        self.assertEqual(rewind['rms'], 0)

    def test_release_closes_the_media_input(self):
        first, released, second = self.run_worker(
            self.decode(0, 1000), {'command': 'release'}, self.decode(0, 1000))
        self.assertTrue(released['released'])
        self.assertFalse(first['reused_input'])
        self.assertFalse(second['reused_input'])
        # A worker waiting in a pool must not keep the video open: Windows
        # refuses to delete a file that FFmpeg still holds.
        copy = self.root / 'pooled.wav'
        copy.write_bytes(self.wav.read_bytes())
        worker = subprocess.Popen([str(args.worker.resolve())], stdin=subprocess.PIPE,
            stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True, encoding='utf-8')
        try:
            def request(payload):
                worker.stdin.write(json.dumps(payload) + '\n'); worker.stdin.flush()
                return json.loads(worker.stdout.readline())
            self.assertEqual(request({'id': 1, **self.decode(0, 1000, copy)})['samples'], 16000)
            self.assertTrue(request({'id': 2, 'command': 'release'})['released'])
            copy.unlink()
            self.assertFalse(copy.exists())
        finally:
            worker.stdin.close()
            worker.wait(timeout=10)
            worker.stdout.close()

    def video_fixture(self, container):
        encoders = subprocess.run([str(args.ffmpeg), '-hide_banner', '-encoders'], capture_output=True,
                                  text=True, timeout=30).stdout
        if ' mpeg4 ' not in encoders or ' aac ' not in encoders:
            self.skipTest('This ffmpeg lacks the mpeg4/aac encoders for a video fixture')
        media = self.root / f'video.{container}'
        subprocess.run([str(args.ffmpeg), '-v', 'error', '-f', 'lavfi', '-i', 'testsrc=size=640x360:rate=25',
                        '-f', 'lavfi', '-i', 'sine=frequency=440:sample_rate=44100', '-t', '6',
                        '-af', "volume=enable='lt(t,2)':volume=0", '-map', '0:v', '-map', '1:a',
                        '-c:v', 'mpeg4', '-q:v', '5', '-g', '25', '-c:a', 'aac', str(media)],
                       check=True, timeout=60)
        return media

    @unittest.skipUnless(args.ffmpeg, 'Pass --ffmpeg to verify seeking with a discarded video stream')
    def test_video_containers_seek_and_resume_with_video_discarded(self):
        for container in ('mp4', 'mkv'):
            with self.subTest(container=container):
                media = self.video_fixture(container)
                tone, before, resumed, rewind = self.run_worker(
                    self.decode(3000, 1000, media), self.decode(1500, 1000, media),
                    self.decode(1800, 1000, media), self.decode(0, 1000, media))
                (fresh,) = self.run_worker(self.decode(1800, 1000, media))
                self.assertGreater(tone['rms'], 0.05)
                # After a seek the AAC decoder has no previous frame to
                # overlap with, so the first samples can be near silent.
                self.assertLessEqual(tone['first_audible'], 1024)
                self.assertFalse(before['resumed_read'])
                # AAC starts the tone within a frame of 2 s on the media clock.
                self.assertTrue(abs(before['first_audible'] - 8000) <= 1024, before)
                self.assertTrue(resumed['resumed_read'])
                self.assertTrue(abs(resumed['first_audible'] - 3200) <= 1024, resumed)
                self.assert_same_audio(resumed, fresh, tolerance_samples=1024)
                self.assertLess(rewind['rms'], 0.01)

    def damaged_aac_fixture(self, name, start, end, seconds=20):
        """An AAC tone in MP4 with bytes [start, end) of the file (as fractions
        of its size) overwritten, like a torrent piece never fetched."""
        listing = ''.join(subprocess.run([str(args.ffmpeg), '-hide_banner', flag], capture_output=True,
                                         text=True, timeout=30).stdout for flag in ('-encoders', '-demuxers'))
        if ' aac ' not in listing or ' lavfi ' not in listing:
            self.skipTest('This ffmpeg lacks the lavfi/aac support for a damaged AAC fixture')
        media = self.root / name
        subprocess.run([str(args.ffmpeg), '-v', 'error', '-f', 'lavfi', '-i',
                        'sine=frequency=440:sample_rate=48000', '-t', str(seconds), '-c:a', 'aac', '-b:a', '128k',
                        '-movflags', '+faststart', str(media)], check=True, timeout=60)
        data = bytearray(media.read_bytes())
        first, last = int(len(data) * start), int(len(data) * end)
        seed = 0x2545F491
        for i in range(first, last):
            seed = (seed * 1103515245 + 12345) & 0x7FFFFFFF
            data[i] = seed >> 16 & 0xFF
        media.write_bytes(bytes(data))
        return media

    @unittest.skipUnless(args.ffmpeg, 'Pass --ffmpeg to verify damaged AAC packets')
    def test_damaged_packets_are_skipped_not_fatal(self):
        media = self.damaged_aac_fixture('damaged.m4a', 0.5, 0.52)
        whole, after = self.run_worker(self.decode(0, 20000, media), self.decode(15000, 2000, media))
        self.assertNotIn('error', whole)
        self.assertGreater(whole['skipped_packets'], 0)
        self.assertGreater(whole['decoded_frames'], whole['skipped_packets'] * 4)
        # The damaged stretch is silent; the timeline keeps its length.
        self.assertEqual(whole['samples'], 320000)
        self.assertGreater(whole['rms'], 0.05)
        self.assertNotIn('error', after)
        self.assertEqual(after['skipped_packets'], 0)
        self.assertGreater(after['rms'], 0.05)

    @unittest.skipUnless(args.ffmpeg, 'Pass --ffmpeg to verify undecodable AAC')
    def test_undecodable_audio_still_fails(self):
        # Silence would make a garbage stream look like a video without speech.
        # The verdict needs ~20 s of packets, so one short chunk is not judged.
        media = self.damaged_aac_fixture('garbage.m4a', 0.1, 1.0, seconds=60)
        short, garbage = self.run_worker(self.decode(5000, 8000, media), self.decode(13000, 30000, media))
        self.assertNotIn('error', short)
        self.assertGreater(short['skipped_packets'], short['decoded_frames'])
        self.assertIn('error', garbage)
        self.assertRegex(garbage['error'], 'Cannot feed audio decoder|Audio frame decoding failed')

    def test_bad_input_does_not_poison_the_next_request(self):
        first, missing, next_chunk = self.run_worker(
            {'command': 'decode', 'source': str(self.wav), 'start_ms': 0, 'duration_ms': 1000},
            {'command': 'decode', 'source': str(self.root / 'missing.wav')},
            {'command': 'decode', 'source': str(self.wav), 'start_ms': 2500, 'duration_ms': 1000})
        self.assertFalse(first['reused_input'])
        self.assertIn('Cannot open media audio:', missing['error'])
        self.assertFalse(next_chunk['reused_input'])
        self.assertEqual(next_chunk['samples'], 16000)
        self.assertGreater(next_chunk['rms'], 0.1)

    def test_errors_are_protocol_messages(self):
        bad, missing, unknown = self.run_worker(
            {'command': 'transcribe', 'source': str(self.wav)},
            {'command': 'decode', 'source': str(self.root / 'missing.wav')},
            {'command': 'unsupported'})
        for event in (bad, missing, unknown):
            self.assertIn('error', event)

    @unittest.skipUnless(args.ffmpeg, 'Pass --ffmpeg to verify multi-track decoding')
    def test_selected_audio_track(self):
        media = self.root / 'tracks.mkv'
        subprocess.run([str(args.ffmpeg), '-v', 'error', '-f', 'lavfi', '-i', 'anullsrc=r=48000:cl=stereo',
                        '-f', 'lavfi', '-i', 'sine=frequency=440:sample_rate=44100', '-t', '4',
                        '-map', '0:a', '-map', '1:a', '-c:a', 'pcm_s16le', str(media)], check=True, timeout=30)
        silence, tone, tone_again = self.run_worker(
            {'command': 'decode', 'source': str(media), 'audio_track': 0, 'start_ms': 1000, 'duration_ms': 1000},
            {'command': 'decode', 'source': str(media), 'audio_track': 1, 'start_ms': 1000, 'duration_ms': 1000},
            {'command': 'decode', 'source': str(media), 'audio_track': 1, 'start_ms': 2000, 'duration_ms': 1000})
        self.assertEqual(silence['rms'], 0)
        self.assertGreater(tone['rms'], 0.05)
        self.assertFalse(silence['reused_input'])
        self.assertFalse(tone['reused_input'])
        self.assertTrue(tone_again['reused_input'])
        self.assertGreater(tone_again['rms'], 0.05)

    @unittest.skipUnless(args.model and args.speech_sample, 'Pass --model and --speech-sample for inference')
    def test_real_model_unicode_path_and_timestamps(self):
        model = self.root / 'mô hình 測試.bin'
        model.hardlink_to(args.model.resolve())
        ready, recognized = self.run_worker(
            {'command': 'init', 'model': str(model), 'gpu': args.gpu},
            {'command': 'transcribe', 'source': str(args.speech_sample.resolve()),
             'start_ms': 0, 'duration_ms': 10000, 'language': 'en'})
        self.assertTrue(ready['ready'])
        self.assertIn('country', ' '.join(s['text'] for s in recognized['segments']).lower())
        for segment in recognized['segments']:
            self.assertTrue(0 <= segment['start_ms'] < segment['end_ms'] <= 10000)

    @unittest.skipUnless(args.model and args.speech_sample and args.vad_model,
                         'Pass --model, --speech-sample and --vad-model for VAD')
    def test_vad_keeps_speech_timestamps_and_skips_a_tone(self):
        ready, speech, tone, without = self.run_worker(
            {'command': 'init', 'model': str(args.model.resolve()), 'gpu': args.gpu,
             'vad_model': str(args.vad_model.resolve())},
            {'command': 'transcribe', 'source': str(args.speech_sample.resolve()),
             'start_ms': 0, 'duration_ms': 10000, 'language': 'en', 'vad': True},
            # Loud enough for the RMS gate, but not speech.
            {'command': 'transcribe', 'source': str(self.wav), 'start_ms': 2000,
             'duration_ms': 2000, 'language': 'en', 'vad': True},
            {'command': 'transcribe', 'source': str(args.speech_sample.resolve()),
             'start_ms': 0, 'duration_ms': 10000, 'language': 'en', 'vad': False})
        self.assertTrue(ready['vad'])
        self.assertTrue(speech['vad'])
        self.assertFalse(without['vad'])
        self.assertIn('country', ' '.join(s['text'] for s in speech['segments']).lower())
        for segment in speech['segments']:
            self.assertTrue(0 <= segment['start_ms'] < segment['end_ms'] <= 10000)
        # VAD trims silence, so speech keeps roughly the same start time.
        self.assertLess(abs(speech['segments'][0]['start_ms'] - without['segments'][0]['start_ms']), 1500)
        self.assertEqual(tone['segments'], [])
        self.assertEqual(tone['language'], 'en')

    @unittest.skipUnless(args.speech_sample and args.vad_model, 'Requires speech and Silero')
    def test_speech_audio_returns_only_timed_pcm_for_external_recognition(self):
        for engine in ('silero', 'fireRed'):
            with self.subTest(engine=engine):
                request = dict(command='speech_audio', start_ms=2000, vad_engine=engine,
                               vad_model=str(args.vad_model.resolve()))
                speech, tone = self.run_worker(
                    dict(request, source=str(args.speech_sample.resolve()), duration_ms=8000),
                    dict(request, source=str(self.wav), duration_ms=2000))
                self.assertEqual(tone['segments'], [])
                self.assertEqual(speech['vad_engine'], engine)
                self.assertTrue(speech['segments'])
                for segment in speech['segments']:
                    start, end = segment['start_ms'], segment['end_ms']
                    self.assertTrue(2000 <= start < end <= 10000)
                    # PCM16 mono at 16 kHz, padded by up to 120 ms per side.
                    size = len(base64.b64decode(segment['pcm'], validate=True))
                    self.assertTrue(32 * (end - start) <= size <= 32 * (end - start + 240))

    @unittest.skipUnless(args.model and args.vad_model and args.speech_sample
                         and args.speech_sample.suffix.lower() == '.wav',
                         'Pass --model, --vad-model and a WAV --speech-sample for speech alignment')
    def test_default_vad_does_not_stretch_a_sentence_across_silence(self):
        # Insert an eight-second pause inside the sample. Whisper can return
        # one sentence spanning both sides after VAD removes the pause.
        paused = self.root / 'paused.wav'
        with wave.open(str(args.speech_sample), 'rb') as sample, wave.open(str(paused), 'wb') as output:
            output.setparams(sample.getparams())
            rate = sample.getframerate()
            output.writeframes(sample.readframes(rate * 3 // 2))
            output.writeframes(bytes(8 * rate * sample.getnchannels() * sample.getsampwidth()))
            output.writeframes(sample.readframes(rate * 20))
        ready, speech = self.run_worker(
            {'command': 'init', 'model': str(args.model.resolve()), 'gpu': args.gpu,
             'vad_model': str(args.vad_model.resolve())},
            {'command': 'transcribe', 'source': str(paused), 'start_ms': 0,
             'duration_ms': 30000, 'language': 'en'})
        self.assertTrue(ready['vad'])
        self.assertTrue(speech['vad'])
        self.assertTrue(any(s['start_ms'] >= 9000 for s in speech['segments']))
        for segment in speech['segments']:
            self.assertTrue(segment['end_ms'] <= 2000 or segment['start_ms'] >= 9000, segment)

    @unittest.skipUnless(args.model and args.speech_sample and args.speech_sample.suffix.lower() == '.wav'
                         and (args.worker.parent / 'ten_vad.dll').is_file(), 'Requires TEN VAD and a WAV sample')
    def test_ten_vad_preserves_delayed_onset_without_silero(self):
        self.check_delayed_onset('ten')

    @unittest.skipUnless(args.model and args.speech_sample and args.speech_sample.suffix.lower() == '.wav',
                         'Requires a model and a WAV sample')
    def test_firered_preserves_delayed_onset_without_silero(self):
        self.check_delayed_onset('fireRed')

    def check_delayed_onset(self, engine):
        delayed = self.root / 'delayed.wav'
        with wave.open(str(args.speech_sample), 'rb') as sample, wave.open(str(delayed), 'wb') as output:
            output.setparams(sample.getparams())
            rate = sample.getframerate()
            output.writeframes(bytes(9 * rate * sample.getnchannels() * sample.getsampwidth()))
            output.writeframes(sample.readframes(rate * 10))
        request = {'command': 'transcribe', 'language': 'en', 'vad_engine': engine}
        _, speech, tone = self.run_worker(
            {'command': 'init', 'model': str(args.model.resolve()), 'gpu': args.gpu},
            dict(request, source=str(delayed), start_ms=2000, duration_ms=25000),
            dict(request, source=str(self.wav), start_ms=2000, duration_ms=2000))
        self.assertEqual(speech['vad_engine'], engine)
        self.assertTrue(speech['segments'])
        self.assertTrue(all(8900 <= s['start_ms'] < s['end_ms'] <= 19000 for s in speech['segments']))
        self.assertEqual(tone['segments'], [])

    @unittest.skipUnless(args.model, 'Pass --model to verify a broken VAD file is ignored')
    def test_unreadable_vad_model_only_disables_vad(self):
        broken = self.root / 'broken-vad.bin'
        broken.write_bytes(b'not a model')
        ready, silent = self.run_worker(
            {'command': 'init', 'model': str(args.model.resolve()), 'gpu': args.gpu, 'vad_model': str(broken)},
            {'command': 'transcribe', 'source': str(self.wav), 'start_ms': 0, 'duration_ms': 1000,
             'language': 'en'})
        self.assertTrue(ready['ready'])
        self.assertFalse(ready['vad'])
        self.assertEqual(silent['segments'], [])

    @unittest.skipUnless(args.model and args.speech_sample, 'Pass --model and --speech-sample for detection')
    def test_language_reuse_window_is_requested_media_time(self):
        def chunks(reuse_ms):
            commands = [{'command': 'init', 'model': str(args.model.resolve()), 'gpu': args.gpu}]
            for position in (0, 2000, 4000):
                commands.append({'command': 'transcribe', 'source': str(args.speech_sample.resolve()),
                    'start_ms': position, 'duration_ms': 2000, 'language': 'auto',
                    **({'language_reuse_ms': reuse_ms} if reuse_ms is not None else {})})
            return self.run_worker(*commands)[1:]
        first, second, default_third = chunks(None)
        self.assertEqual(first['language'], 'en')
        self.assertGreaterEqual(second['language_confidence'], 0.75)
        self.assertTrue(default_third['language_reused'])
        *_, short_third = chunks(1000)
        self.assertFalse(short_third['language_reused'])
        self.assertGreater(short_third['timings']['detect_ms'], 0)

    @unittest.skipUnless(args.model and args.japanese_sample, 'Pass --model and --japanese-sample for Japanese inference')
    def test_japanese_explicit_and_auto_keep_requested_timeline(self):
        ready, explicit, auto = self.run_worker(
            {'command': 'init', 'model': str(args.model.resolve()), 'gpu': args.gpu},
            {'command': 'transcribe', 'source': str(args.japanese_sample.resolve()),
             'start_ms': 0, 'duration_ms': 8000, 'language': 'ja'},
            {'command': 'transcribe', 'source': str(args.japanese_sample.resolve()),
             'start_ms': 0, 'duration_ms': 1000, 'language': 'auto'})
        self.assertTrue(ready['ready'])
        self.assertEqual(explicit['language'], 'ja')
        text = ''.join(s['text'] for s in explicit['segments'])
        self.assertTrue(any('\u3040' <= c <= '\u30ff' for c in text))
        self.assertEqual(auto['language'], 'ja')
        self.assertEqual(auto['audio_ms'], 1000)
        for event, limit in ((explicit, 8000), (auto, 1000)):
            for segment in event['segments']:
                self.assertTrue(0 <= segment['start_ms'] < segment['end_ms'] <= limit)

    @unittest.skipUnless(args.model, 'Pass --model for recognition silence gate')
    def test_auto_context_does_not_turn_later_audio_into_silent_chunk_subtitles(self):
        _, silent = self.run_worker(
            {'command': 'init', 'model': str(args.model.resolve()), 'gpu': args.gpu},
            {'command': 'transcribe', 'source': str(self.wav),
             'start_ms': 0, 'duration_ms': 1000, 'language': 'auto'})
        self.assertEqual(silent['segments'], [])
        self.assertEqual(silent['audio_ms'], 1000)

    @unittest.skipUnless(args.model and args.japanese_sample and args.test_gpu_startup,
                         'Requires GPU and a helper built with CB_SUBTITLE_TEST_HOOKS=ON')
    def test_cpu_delivers_cues_during_gpu_warmup_then_hands_off(self):
        with tempfile.TemporaryFile(mode='w+', encoding='utf-8') as log:
            worker = subprocess.Popen([str(args.worker.resolve())], stdin=subprocess.PIPE,
                stdout=subprocess.PIPE, stderr=log, text=True, encoding='utf-8')
            def request(payload):
                worker.stdin.write(json.dumps(payload) + '\n'); worker.stdin.flush()
                return json.loads(worker.stdout.readline())
            try:
                initialized = request({'id': 1, 'command': 'init', 'model': str(args.model.resolve()),
                    'gpu': True, 'test_warmup_delay_ms': 6000})
                self.assertTrue(initialized['accelerated'])
                command = {'command': 'transcribe', 'source': str(args.japanese_sample.resolve()),
                    'start_ms': 0, 'duration_ms': 8000, 'language': 'ja'}
                started = time.monotonic()
                first = request({'id': 2, **command})
                self.assertLess(time.monotonic() - started, 5)
                self.assertEqual(first['backend'], 'cpu-startup')
                self.assertTrue(first['segments'])
                time.sleep(6)
                second = request({'id': 3, **command})
                self.assertEqual(second['backend'], 'gpu')
                self.assertEqual(second['language'], 'ja')
                self.assertTrue(second['segments'])
            finally:
                worker.terminate()
                try: worker.wait(timeout=5)
                except subprocess.TimeoutExpired: worker.kill(); worker.wait()
                worker.stdin.close()
                worker.stdout.close()

    @unittest.skipUnless(args.model and args.japanese_sample, 'Requires a Japanese speech fixture')
    def test_metadata_hint_avoids_redundant_language_detection(self):
        _, recognized = self.run_worker(
            {'command': 'init', 'model': str(args.model.resolve()), 'gpu': args.gpu},
            {'command': 'transcribe', 'source': str(args.japanese_sample.resolve()),
             'start_ms': 0, 'duration_ms': 8000, 'language': 'auto', 'language_hint': 'ja'})
        self.assertEqual(recognized['language'], 'ja')
        self.assertEqual(recognized['timings']['detect_ms'], 0)

    @unittest.skipUnless(args.model and args.japanese_sample, 'Requires a Japanese speech fixture')
    def test_confident_language_is_reused_only_for_contiguous_audio(self):
        commands = [{'command': 'init', 'model': str(args.model.resolve()), 'gpu': args.gpu}]
        for position in (0, 2000, 4000, 0):
            commands.append({'command': 'transcribe', 'source': str(args.japanese_sample.resolve()),
                'start_ms': position, 'duration_ms': 2000, 'language': 'auto'})
        _, first, second, reused, rewind = self.run_worker(*commands)
        self.assertEqual([e['language'] for e in (first, second, reused, rewind)], ['ja'] * 4)
        self.assertGreaterEqual(first['language_confidence'], 0.75)
        self.assertGreaterEqual(second['language_confidence'], 0.75)
        self.assertTrue(reused['language_reused'])
        self.assertEqual(reused['timings']['detect_ms'], 0)
        self.assertFalse(rewind['language_reused'])
        self.assertGreater(rewind['timings']['detect_ms'], 0)


if __name__ == '__main__':
    unittest.main(argv=['test_worker.py', *remaining])
