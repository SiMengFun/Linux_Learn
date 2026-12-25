// camera_yolo: V4L2(MJPEG) -> cv::imdecode -> RKNN YOLOv5 -> draw boxes
// Output modes:
//   --fifo <path>    write annotated BGRA frames (camera size) to a FIFO for gst-launch + kmssink
//   --no-display     no output (only stats/log)
// Usage: ./camera_yolo <model.rknn> [video_device] [--fifo <path>] [--no-display]

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <unistd.h>
#include <fcntl.h>
#include <errno.h>
#include <signal.h>
#include <sys/time.h>
#include <sys/ioctl.h>
#include <sys/select.h>
#include <sys/mman.h>
#include <linux/videodev2.h>
#include <setjmp.h>
#include <jpeglib.h>
#include <vector>

#include <opencv2/core/core.hpp>
#include <opencv2/imgcodecs.hpp>
#include <opencv2/imgproc.hpp>

#include "postprocess.h"
#include "rknn_api.h"

static volatile sig_atomic_t g_stop = 0;
static void on_sigint(int) { g_stop = 1; }

static double now_ms() {
  struct timeval t;
  gettimeofday(&t, NULL);
  return t.tv_sec * 1000.0 + t.tv_usec / 1000.0;
}

static const char* fourcc_str(uint32_t f, char* s) {
  s[0] = f & 0xff; s[1] = (f >> 8) & 0xff; s[2] = (f >> 16) & 0xff; s[3] = (f >> 24) & 0xff; s[4] = 0;
  return s;
}

/* ---------------------- JPEG decode (libjpeg) ------------------ */
struct JpegErrorMgr {
  struct jpeg_error_mgr pub;
  jmp_buf               jb;
};

static void jpeg_error_exit(j_common_ptr ci) {
  JpegErrorMgr* e = (JpegErrorMgr*)ci->err;
  longjmp(e->jb, 1);
}

// Decode MJPEG buffer to RGB (cv::Mat CV_8UC3, RGB order).
static bool jpeg_decode_rgb(const std::vector<uint8_t>& jpg, cv::Mat& rgb) {
  struct jpeg_decompress_struct cinfo;
  JpegErrorMgr                  jerr;
  memset(&cinfo, 0, sizeof(cinfo));
  cinfo.err           = jpeg_std_error(&jerr.pub);
  jerr.pub.error_exit = jpeg_error_exit;
  if (setjmp(jerr.jb)) {
    jpeg_destroy_decompress(&cinfo);
    return false;
  }
  jpeg_create_decompress(&cinfo);
  jpeg_mem_src(&cinfo, (unsigned char*)jpg.data(), (unsigned long)jpg.size());
  jpeg_read_header(&cinfo, TRUE);
  cinfo.out_color_space      = JCS_RGB;
  cinfo.dct_method           = JDCT_IFAST;
  cinfo.do_fancy_upsampling  = FALSE;
  jpeg_start_decompress(&cinfo);

  const int w = cinfo.output_width;
  const int h = cinfo.output_height;
  rgb.create(h, w, CV_8UC3);
  while (cinfo.output_scanline < cinfo.output_height) {
    unsigned char* row = rgb.ptr(cinfo.output_scanline);
    jpeg_read_scanlines(&cinfo, &row, 1);
  }
  jpeg_finish_decompress(&cinfo);
  jpeg_destroy_decompress(&cinfo);
  return true;
}

/* ------------------------- V4L2 camera ------------------------- */
struct V4l2Cam {
  int               fd  = -1;
  int               w   = 0;
  int               h   = 0;
  struct Buffer { void* start; size_t len; };
  std::vector<Buffer> bufs;
  int               nbuf = 4;

  bool open_dev(const char* dev) {
    fd = ::open(dev, O_RDWR | O_NONBLOCK);
    if (fd < 0) { perror("open camera"); return false; }

    struct v4l2_capability cap;
    if (ioctl(fd, VIDIOC_QUERYCAP, &cap) < 0) { perror("VIDIOC_QUERYCAP"); return false; }
    printf("camera: driver=%s card=%s\n", cap.driver, cap.card);

    struct v4l2_format fmt;
    memset(&fmt, 0, sizeof(fmt));
    fmt.type                = V4L2_BUF_TYPE_VIDEO_CAPTURE;
    fmt.fmt.pix.width       = 1280;
    fmt.fmt.pix.height      = 720;
    fmt.fmt.pix.pixelformat = V4L2_PIX_FMT_MJPEG;
    fmt.fmt.pix.field       = V4L2_FIELD_NONE;
    if (ioctl(fd, VIDIOC_S_FMT, &fmt) < 0) { perror("VIDIOC_S_FMT"); return false; }
    w = fmt.fmt.pix.width;
    h = fmt.fmt.pix.height;
    char s[8];
    printf("camera format: %dx%d %s sizeimage=%d\n", w, h, fourcc_str(fmt.fmt.pix.pixelformat, s),
           fmt.fmt.pix.sizeimage);
    if (fmt.fmt.pix.pixelformat != V4L2_PIX_FMT_MJPEG)
      printf("WARNING: camera does not use MJPEG\n");

    struct v4l2_requestbuffers req;
    memset(&req, 0, sizeof(req));
    req.count  = nbuf;
    req.type   = V4L2_BUF_TYPE_VIDEO_CAPTURE;
    req.memory = V4L2_MEMORY_MMAP;
    if (ioctl(fd, VIDIOC_REQBUFS, &req) < 0) { perror("VIDIOC_REQBUFS"); return false; }
    nbuf = req.count;
    bufs.resize(nbuf);

    for (int i = 0; i < nbuf; i++) {
      struct v4l2_buffer b;
      memset(&b, 0, sizeof(b));
      b.type   = V4L2_BUF_TYPE_VIDEO_CAPTURE;
      b.memory = V4L2_MEMORY_MMAP;
      b.index  = i;
      if (ioctl(fd, VIDIOC_QUERYBUF, &b) < 0) { perror("VIDIOC_QUERYBUF"); return false; }
      bufs[i].len   = b.length;
      bufs[i].start = mmap(NULL, b.length, PROT_READ | PROT_WRITE, MAP_SHARED, fd, b.m.offset);
      if (bufs[i].start == MAP_FAILED) { perror("mmap"); return false; }
      if (ioctl(fd, VIDIOC_QBUF, &b) < 0) { perror("VIDIOC_QBUF"); return false; }
    }

    int type = V4L2_BUF_TYPE_VIDEO_CAPTURE;
    if (ioctl(fd, VIDIOC_STREAMON, &type) < 0) { perror("VIDIOC_STREAMON"); return false; }
    return true;
  }

  // Fetch the newest available frame (drain queued buffers, keep last).
  bool grab(std::vector<uint8_t>& out) {
    fd_set fds;
    FD_ZERO(&fds);
    FD_SET(fd, &fds);
    struct timeval tv = {2, 0};
    int r = select(fd + 1, &fds, NULL, NULL, &tv);
    if (r <= 0) return false;

    bool got = false;
    for (;;) {
      struct v4l2_buffer b;
      memset(&b, 0, sizeof(b));
      b.type   = V4L2_BUF_TYPE_VIDEO_CAPTURE;
      b.memory = V4L2_MEMORY_MMAP;
      if (ioctl(fd, VIDIOC_DQBUF, &b) < 0) break;
      out.assign((uint8_t*)bufs[b.index].start, (uint8_t*)bufs[b.index].start + b.bytesused);
      got = true;
      ioctl(fd, VIDIOC_QBUF, &b);
      fd_set f2;
      FD_ZERO(&f2);
      FD_SET(fd, &f2);
      struct timeval zero = {0, 0};
      if (select(fd + 1, &f2, NULL, NULL, &zero) <= 0) break;
    }
    return got;
  }
};

/* ------------------------- FIFO sink --------------------------- */
struct FifoSink {
  int fd = -1;
  int w  = 0;
  int h  = 0;

  bool open_path(const char* path, int width, int height) {
    w  = width;
    h  = height;
    fd = ::open(path, O_WRONLY);
    if (fd < 0) { perror("open fifo"); return false; }
    printf("fifo: %s (%dx%d BGRA)\n", path, w, h);
    return true;
  }

  bool write_frame(const cv::Mat& rgb) {
    if (fd < 0 || rgb.empty()) return false;
    static cv::Mat bgra;
    cv::cvtColor(rgb, bgra, cv::COLOR_RGB2BGRA);
    const uint8_t* p     = bgra.data;
    size_t         total = (size_t)w * h * 4;
    size_t         off   = 0;
    while (off < total) {
      ssize_t n = ::write(fd, p + off, total - off);
      if (n <= 0) {
        if (errno == EINTR) continue;
        return false;
      }
      off += (size_t)n;
    }
    return true;
  }
};

/* --------------------------- model load ------------------------ */
static unsigned char* load_model(const char* filename, int* model_size) {
  FILE* fp = fopen(filename, "rb");
  if (fp == NULL) { printf("Open file %s failed.\n", filename); return NULL; }
  fseek(fp, 0, SEEK_END);
  int size = ftell(fp);
  fseek(fp, 0, SEEK_SET);
  unsigned char* data = (unsigned char*)malloc(size);
  if (data == NULL) { fclose(fp); return NULL; }
  if (fread(data, 1, size, fp) != (size_t)size) { free(data); fclose(fp); return NULL; }
  fclose(fp);
  *model_size = size;
  return data;
}

static void dump_tensor_attr(rknn_tensor_attr* attr) {
  printf("  index=%d, name=%s, dims=[%d,%d,%d,%d], type=%s, fmt=%s, zp=%d, scale=%f\n",
         attr->index, attr->name, attr->dims[0], attr->dims[1], attr->dims[2], attr->dims[3],
         get_type_string(attr->type), get_format_string(attr->fmt), attr->zp, attr->scale);
}

int main(int argc, char** argv) {
  setvbuf(stdout, NULL, _IOLBF, 0);
  if (argc < 2) {
    printf("Usage: %s <model.rknn> [video_device] [--fifo <path>] [--no-display]\n", argv[0]);
    return -1;
  }
  const char* model_path = argv[1];
  const char* video_dev  = "/dev/video9";
  const char* fifo_path  = NULL;
  for (int i = 2; i < argc; i++) {
    if (strcmp(argv[i], "--fifo") == 0 && i + 1 < argc) {
      fifo_path = argv[++i];
    } else if (strncmp(argv[i], "--fifo=", 7) == 0) {
      fifo_path = argv[i] + 7;
    } else if (strcmp(argv[i], "--no-display") == 0) {
      fifo_path = NULL;
    } else {
      video_dev = argv[i];
    }
  }
  signal(SIGINT, on_sigint);

  V4l2Cam cam;
  if (!cam.open_dev(video_dev)) { printf("camera open failed\n"); return -1; }

  /* ---------------- rknn init ---------------- */
  int model_data_size = 0;
  unsigned char* model_data = load_model(model_path, &model_data_size);
  if (!model_data) return -1;

  rknn_context ctx;
  int ret = rknn_init(&ctx, model_data, model_data_size, 0, NULL);
  if (ret < 0) { printf("rknn_init error ret=%d\n", ret); return -1; }

  rknn_sdk_version version;
  rknn_query(ctx, RKNN_QUERY_SDK_VERSION, &version, sizeof(version));
  printf("sdk version: %s driver version: %s\n", version.api_version, version.drv_version);

  rknn_input_output_num io_num;
  rknn_query(ctx, RKNN_QUERY_IN_OUT_NUM, &io_num, sizeof(io_num));

  rknn_tensor_attr input_attrs[io_num.n_input];
  memset(input_attrs, 0, sizeof(input_attrs));
  for (int i = 0; i < io_num.n_input; i++) {
    input_attrs[i].index = i;
    rknn_query(ctx, RKNN_QUERY_INPUT_ATTR, &input_attrs[i], sizeof(rknn_tensor_attr));
    dump_tensor_attr(&input_attrs[i]);
  }
  rknn_tensor_attr output_attrs[io_num.n_output];
  memset(output_attrs, 0, sizeof(output_attrs));
  for (int i = 0; i < io_num.n_output; i++) {
    output_attrs[i].index = i;
    rknn_query(ctx, RKNN_QUERY_OUTPUT_ATTR, &output_attrs[i], sizeof(rknn_tensor_attr));
    dump_tensor_attr(&output_attrs[i]);
  }

  int model_w = 0, model_h = 0, model_c = 3;
  if (input_attrs[0].fmt == RKNN_TENSOR_NCHW) {
    model_c = input_attrs[0].dims[1];
    model_w = input_attrs[0].dims[2];
    model_h = input_attrs[0].dims[3];
  } else {
    model_w = input_attrs[0].dims[1];
    model_h = input_attrs[0].dims[2];
    model_c = input_attrs[0].dims[3];
  }
  printf("model input: %dx%d x%d\n", model_w, model_h, model_c);

  std::vector<float>   out_scales;
  std::vector<int32_t> out_zps;
  for (int i = 0; i < io_num.n_output; i++) {
    out_scales.push_back(output_attrs[i].scale);
    out_zps.push_back(output_attrs[i].zp);
  }

  rknn_input inputs[1];
  memset(inputs, 0, sizeof(inputs));
  inputs[0].index        = 0;
  inputs[0].type         = RKNN_TENSOR_UINT8;
  inputs[0].fmt          = RKNN_TENSOR_NHWC;
  inputs[0].size         = model_w * model_h * model_c;
  inputs[0].pass_through = 0;

  rknn_output outputs[io_num.n_output];
  memset(outputs, 0, sizeof(outputs));
  for (int i = 0; i < io_num.n_output; i++) outputs[i].want_float = 0;

  FifoSink fifo;
  if (fifo_path) {
    if (!fifo.open_path(fifo_path, cam.w, cam.h)) {
      printf("fifo open failed, run without display\n");
      fifo_path = NULL;
    }
  }

  /* ---------------- main loop ---------------- */
  std::vector<uint8_t> jpg;
  cv::Mat frame, rgb, input_img;
  long   frames = 0, fail = 0;
  int    det_frames = 0, det_total = 0;
  double t0 = now_ms(), t_fps = t0;
  double sum_grab = 0, sum_dec = 0, sum_pre = 0, sum_inf = 0, sum_post = 0, sum_draw = 0,
         sum_out = 0;

  while (!g_stop) {
    double ta = now_ms();
    if (!cam.grab(jpg) || jpg.empty()) { fail++; usleep(2000); continue; }
    double tb = now_ms();

    frame = cv::Mat();
    if (!jpeg_decode_rgb(jpg, frame)) {
      if (++fail > 100) { printf("jpeg decode failed too many times\n"); break; }
      continue;
    }
    fail = 0;
    double tc = now_ms();

    // frame is RGB already: resize directly for the model
    cv::resize(frame, input_img, cv::Size(model_w, model_h), 0, 0, cv::INTER_LINEAR);
    inputs[0].buf = input_img.data;
    double td = now_ms();

    rknn_inputs_set(ctx, io_num.n_input, inputs);
    rknn_run(ctx, NULL);
    rknn_outputs_get(ctx, io_num.n_output, outputs, NULL);
    double te = now_ms();

    float scale_w = (float)model_w / frame.cols;
    float scale_h = (float)model_h / frame.rows;

    detect_result_group_t group;
    memset(&group, 0, sizeof(group));
    post_process((int8_t*)outputs[0].buf, (int8_t*)outputs[1].buf, (int8_t*)outputs[2].buf, model_h,
                 model_w, BOX_THRESH, NMS_THRESH, scale_w, scale_h, out_zps, out_scales, &group);
    rknn_outputs_release(ctx, io_num.n_output, outputs);
    double tf = now_ms();

    for (int i = 0; i < group.count; i++) {
      detect_result_t* d = &group.results[i];
      char text[64];
      snprintf(text, sizeof(text), "%s %.0f%%", d->name, d->prop * 100);
      cv::rectangle(frame, cv::Point(d->box.left, d->box.top),
                    cv::Point(d->box.right, d->box.bottom), cv::Scalar(0, 0, 255), 3);
      cv::putText(frame, text, cv::Point(d->box.left, d->box.top + 22), cv::FONT_HERSHEY_SIMPLEX,
                  0.7, cv::Scalar(255, 0, 0), 2);
    }
    double tg = now_ms();

    if (fifo_path) {
      if (!fifo.write_frame(frame)) {
        printf("fifo write failed, display disabled\n");
        fifo_path = NULL;
      }
    }
    double th = now_ms();

    frames++;
    det_frames++;
    det_total += group.count;
    sum_grab += tb - ta;
    sum_dec += tc - tb;
    sum_pre += td - tc;
    sum_inf += te - td;
    sum_post += tf - te;
    sum_draw += tg - tf;
    sum_out += th - tg;

    double now = now_ms();
    if (now - t_fps >= 2000.0) {
      double fps = frames * 1000.0 / (now - t0);
      printf("[stats] fps=%.1f det=%.1f | grab=%.0f dec=%.0f pre=%.0f inf=%.0f post=%.0f "
             "draw=%.0f out=%.0f (ms/frame)\n",
             fps, det_frames ? (double)det_total / det_frames : 0.0, sum_grab / frames,
             sum_dec / frames, sum_pre / frames, sum_inf / frames, sum_post / frames,
             sum_draw / frames, sum_out / frames);
      frames = 0;
      det_frames = 0;
      det_total = 0;
      sum_grab = sum_dec = sum_pre = sum_inf = sum_post = sum_draw = sum_out = 0;
      t_fps = now;
      t0 = now;
    }
  }

  printf("exit\n");
  deinitPostProcess();
  rknn_destroy(ctx);
  free(model_data);
  return 0;
}