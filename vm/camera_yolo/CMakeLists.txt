cmake_minimum_required(VERSION 3.4.1)
project(camera_yolo CXX)

set(CMAKE_C_FLAGS "${CMAKE_C_FLAGS} -Wl,--allow-shlib-undefined")
set(CMAKE_CXX_FLAGS "${CMAKE_CXX_FLAGS} -std=c++11 -Wl,--allow-shlib-undefined")

set(SDK_DIR "$ENV{HOME}/Tspi/linux/tspi_linux_repo_sdk" CACHE PATH "Rockchip SDK root")
set(EXAMPLES ${SDK_DIR}/external/rknpu2/examples)
set(RKNN_API_PATH ${SDK_DIR}/external/rknpu2/runtime/RK356X/Linux/librknn_api)
set(RGA_PATH ${EXAMPLES}/3rdparty/rga/RK356X)
set(OpenCV_DIR ${EXAMPLES}/3rdparty/opencv/opencv-linux-aarch64/share/OpenCV)
set(JPEG_ROOT ${SDK_DIR}/buildroot/output/rockchip_rk3566/host/aarch64-buildroot-linux-gnu/sysroot/usr)
set(JPEG_LIB ${JPEG_ROOT}/lib/libjpeg.so.62)
set(MODEL_DIR ${EXAMPLES}/rknn_yolov5_demo/model)
foreach(header jconfig.h jmorecfg.h jpeglib.h)
  configure_file("${JPEG_ROOT}/include/${header}" "${CMAKE_BINARY_DIR}/jpeg/${header}" COPYONLY)
endforeach()

find_package(OpenCV REQUIRED)

include_directories(
  ${RKNN_API_PATH}/include
  ${RGA_PATH}/include
  ${CMAKE_SOURCE_DIR}/include
  ${CMAKE_BINARY_DIR}/jpeg
  ${OpenCV_INCLUDE_DIRS}
)
link_directories(${OpenCV_LIBRARY_DIRS})

set(CMAKE_INSTALL_PREFIX ${CMAKE_SOURCE_DIR}/install/camera_yolo_Linux)
set(CMAKE_INSTALL_RPATH "lib")

add_executable(camera_yolo
  src/main_camera.cc
  src/postprocess.cc
)

target_link_libraries(camera_yolo
  ${RKNN_API_PATH}/aarch64/librknnrt.so
  ${JPEG_LIB}
  ${OpenCV_LIBS}
)

install(TARGETS camera_yolo DESTINATION ./)
install(PROGRAMS ${RKNN_API_PATH}/aarch64/librknnrt.so DESTINATION lib)
install(FILES "${MODEL_DIR}/coco_80_labels_list.txt" DESTINATION model)
install(FILES "${MODEL_DIR}/RK356X/yolov5s-640-640.rknn" DESTINATION model/RK356X)
