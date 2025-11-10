%% 物理引导去噪系统 - 主程序
% =======================================================================
% 功能：基于物理约束的去噪 + 自动噪声估计
% 方法：L曲线法 + 残差分析
% 版本：MATLAB R2023b (兼容R2020a+)
% 
% 改进：
%   - 调用统一的 visualization_functions.m 模块
%   - 增强物理约束，防止过拟合
%   - 支持所有15个数据集去噪
%   - 仅输出最终去噪对比图（3×5布局，1:1比例）
% =======================================================================

clear; clc; close all;

fprintf('\n');
fprintf('========================================================\n');
fprintf('   物理引导去噪系统 (Physics-Guided Denoising)\n');
fprintf('   自动噪声估计 + L曲线优化 [全数据集版]\n');
fprintf('========================================================\n');
fprintf('\n');

%% ==================== 步骤1：加载数据 ====================
fprintf('【步骤1/5】加载实验数据...\n');
dataset = load_carburizing_data();

% 选择用于去噪的数据集
dataset_indices = 1:15;  % 所有15个数据集

fprintf('  选择数据集: 全部15组\n');

total_points = sum(arrayfun(@(x) length(x.depths), dataset(dataset_indices)));
fprintf('  数据集数量: %d组\n', length(dataset_indices));
fprintf('  总测点数: %d\n', total_points);

% 统计工艺类型
carb_only = sum(strcmp({dataset(dataset_indices).process_type}, 'carb_only'));
pulse = sum(strcmp({dataset(dataset_indices).process_type}, 'pulse'));
carb_diff = sum(strcmp({dataset(dataset_indices).process_type}, 'carb_diff'));
fprintf('  工艺分布: 纯强渗=%d, 脉冲=%d, 强渗+扩散=%d\n\n', carb_only, pulse, carb_diff);

%% ==================== 步骤2：L曲线扫描 ====================
fprintf('【步骤2/5】L曲线扫描 - 寻找最优权重...\n');

% 细化的权重比例扫描
alpha_beta_ratios = [0.01, 0.02, 0.05, 0.1, 0.2, 0.5, 1.0, 2.0, 5.0, 10.0];
n_ratios = length(alpha_beta_ratios);

fprintf('  扫描范围: α/β ∈ [%.3f, %.1f]\n', min(alpha_beta_ratios), max(alpha_beta_ratios));
fprintf('  扫描点数: %d\n', n_ratios);
fprintf('  预计时间: %d-%d分钟\n\n', round(n_ratios*0.5), round(n_ratios*2));

L_curve_data = struct('ratio', {}, 'L_data', {}, 'L_physics', {}, 'C_denoised', {}, 'noise_est', {});

tic;  % 开始计时
for idx = 1:n_ratios
    ratio = alpha_beta_ratios(idx);
    fprintf('  [%d/%d] α/β = %.3f ... ', idx, n_ratios, ratio);
    
    % 执行优化去噪（增强约束版本）
    result = physics_guided_denoise_single(dataset(dataset_indices), ...
        'alpha_beta_ratio', ratio, ...
        'verbose', false, ...
        'beta_base', 100.0);
    
    L_curve_data(idx).ratio = ratio;
    L_curve_data(idx).L_data = result.L_data;
    L_curve_data(idx).L_physics = result.L_physics;
    L_curve_data(idx).C_denoised = result.C_denoised;
    L_curve_data(idx).noise_est = result.noise_estimate;
    L_curve_data(idx).residuals = result.residuals;
    L_curve_data(idx).x_grid = result.x_grid;
    L_curve_data(idx).dataset_id = result.dataset_id;
    
    fprintf('L_data=%.6f, L_physics=%.6f, noise≈%.1f%% (%.1fs)\n', ...
        result.L_data, result.L_physics, result.noise_estimate*100, toc);
end

total_time = toc;
fprintf('  L曲线扫描完成！总耗时: %.1f分钟\n\n', total_time/60);

%% ==================== 步骤3：L曲线分析 ====================
fprintf('【步骤3/5】L曲线分析 - 寻找拐点...\n');

% 提取L曲线数据
L_physics_all = [L_curve_data.L_physics];
L_data_all = [L_curve_data.L_data];

% 过滤无效点
valid_mask = L_physics_all > 1e-10 & L_data_all > 1e-10;
if sum(valid_mask) < 3
    warning('有效数据点太少！使用所有点。');
    valid_mask = true(size(valid_mask));
end

% 寻找拐点
valid_indices = find(valid_mask);
corner_idx_in_valid = find_L_curve_corner(L_physics_all(valid_mask), L_data_all(valid_mask));
corner_idx = valid_indices(corner_idx_in_valid);

optimal_ratio = alpha_beta_ratios(corner_idx);

fprintf('  有效点数: %d/%d\n', sum(valid_mask), n_ratios);
fprintf('  拐点位置: α/β = %.3f\n', optimal_ratio);
fprintf('  对应噪声估计: %.2f%%\n', L_curve_data(corner_idx).noise_est*100);
fprintf('  数据损失: %.6f\n', L_curve_data(corner_idx).L_data);
fprintf('  物理损失: %.6f\n\n', L_curve_data(corner_idx).L_physics);

%% ==================== 步骤4：残差分析 ====================
fprintf('【步骤4/5】残差分析 - 验证噪声估计...\n');

optimal_residuals = L_curve_data(corner_idx).residuals;

% 统计分析
residual_mean = mean(optimal_residuals);
residual_std = std(optimal_residuals);
residual_median = median(abs(optimal_residuals));
residual_max = max(abs(optimal_residuals));

fprintf('  残差统计（%d个测点）：\n', length(optimal_residuals));
fprintf('    均值: %.4f (系统性偏差)\n', residual_mean);
fprintf('    标准差: %.4f (随机噪声)\n', residual_std);
fprintf('    中位数: %.4f\n', residual_median);
fprintf('    最大值: %.4f\n', residual_max);

% 正态性检验
if length(optimal_residuals) > 3
    [h, p] = kstest(optimal_residuals/residual_std);
    if h == 0
        fprintf('  正态性检验: 通过 (p=%.3f) ✓\n', p);
        fprintf('  → 残差主要是随机噪声\n');
    else
        fprintf('  正态性检验: 未通过 (p=%.3f) ⚠️\n', p);
        fprintf('  → 可能存在系统性误差\n');
    end
end

% 最终噪声估计
final_noise_estimate = residual_std;
if length(optimal_residuals) > 10
    noise_confidence_interval = [residual_std - 1.96*residual_std/sqrt(length(optimal_residuals)), ...
                                  residual_std + 1.96*residual_std/sqrt(length(optimal_residuals))];
else
    noise_confidence_interval = [residual_std * 0.5, residual_std * 1.5];
end

fprintf('\n  【最终噪声估计】\n');
fprintf('  点估计: %.2f%%\n', final_noise_estimate*100);
fprintf('  95%%置信区间: [%.2f%%, %.2f%%]\n', ...
    noise_confidence_interval(1)*100, noise_confidence_interval(2)*100);

% 判断合理性
if final_noise_estimate < 0.02
    fprintf('  ⚠️  警告: 噪声估计过小(<2%%)，可能过拟合！\n');
elseif final_noise_estimate > 0.25
    fprintf('  ⚠️  警告: 噪声估计过大(>25%%)！\n');
else
    fprintf('  ✓ 噪声估计在合理范围内(2%%-25%%)\n');
end
fprintf('\n');

%% ==================== 步骤4.5：高级噪声分析（系统性偏差识别） ====================
fprintf('【步骤4.5/6】高级噪声分析 - 识别系统性偏差与随机噪声...\n\n');

% 提取对应的深度和浓度数据
optimal_x_grid = L_curve_data(corner_idx).x_grid;
optimal_C_denoised = L_curve_data(corner_idx).C_denoised;

% 提取原始实验数据点对应的深度和浓度
x_data_all = [];
y_data_all = [];
for i = 1:length(dataset_indices)
    ds_idx = dataset_indices(i);
    x_data_all = [x_data_all; dataset(ds_idx).depths(:)];
    y_data_all = [y_data_all; dataset(ds_idx).exp_values(:)];
end

% 执行高级噪声分析
advanced_noise_results = advanced_noise_analysis(optimal_residuals, x_data_all, y_data_all, struct('name', 'All_Datasets'));

% 生成高级噪声分析可视化
fprintf('  生成高级噪声分析可视化...');
plot_advanced_noise_analysis(advanced_noise_results, optimal_residuals, x_data_all, y_data_all, 'All_Datasets');
fprintf(' ✓\n');

% 打印关键发现
fprintf('\n  【关键发现】\n');
if advanced_noise_results.diagnosis.has_systematic_bias
    fprintf('  ⚠️  检测到系统性偏差！\n');
    fprintf('  偏差来源: %s\n', strjoin(advanced_noise_results.diagnosis.bias_sources, ', '));
    fprintf('  系统性标准差: %.4f (%.2f%%)\n', ...
            advanced_noise_results.decomposition.systematic_std, ...
            advanced_noise_results.decomposition.systematic_percentage);
else
    fprintf('  ✓ 未检测到显著系统性偏差\n');
end

fprintf('  随机噪声标准差: %.4f (%.2f%%)\n', ...
        advanced_noise_results.decomposition.random_std, ...
        advanced_noise_results.decomposition.random_percentage);

if isfield(advanced_noise_results.decomposition, 'snr_db')
    fprintf('  信噪比 (SNR): %.2f dB\n', advanced_noise_results.decomposition.snr_db);
end

fprintf('\n');

%% ==================== 步骤5：可视化（仅输出最终去噪对比） ====================
fprintf('【步骤5/6】生成最终去噪对比图...\n');

% 创建输出目录
output_dir = './denoise_results';
if ~exist(output_dir, 'dir')
    mkdir(output_dir);
end

% 生成最终去噪对比图（3×5布局，1:1比例）
fprintf('  生成15组数据的去噪对比图...');
fig = plot_final_denoise_comparison(dataset(dataset_indices), L_curve_data(corner_idx), final_noise_estimate);
saveas(fig, fullfile(output_dir, 'final_denoise_comparison.png'));
fprintf(' ✓\n');

fprintf('  图表生成完成！\n');

%% ==================== 步骤6：分工艺统计 ====================
fprintf('\n【步骤6/6】分工艺噪声估计...\n');

% 提取每个数据集的去噪结果
optimal_result = L_curve_data(corner_idx);

% 按工艺类型分组
carb_only_idx = find(strcmp({dataset(dataset_indices).process_type}, 'carb_only'));
pulse_idx = find(strcmp({dataset(dataset_indices).process_type}, 'pulse'));
carb_diff_idx = find(strcmp({dataset(dataset_indices).process_type}, 'carb_diff'));

% 分别计算残差
data_idx = 0;
for i = 1:length(dataset_indices)
    n_points = length(dataset(dataset_indices(i)).depths);
    data_idx = data_idx + n_points;
end

% 重新计算（按数据集分组）
data_idx = 0;
for i = 1:length(dataset_indices)
    ds_idx = dataset_indices(i);
    n_points = length(dataset(ds_idx).depths);
    res_segment = optimal_residuals(data_idx+1:data_idx+n_points);
    data_idx = data_idx + n_points;
end

% 统计各工艺的残差
all_res_carb = [];
all_res_pulse = [];
all_res_diff = [];

data_idx = 0;
for i = 1:length(dataset_indices)
    ds_idx = dataset_indices(i);
    n_points = length(dataset(ds_idx).depths);
    res_segment = optimal_residuals(data_idx+1:data_idx+n_points);
    
    if strcmp(dataset(ds_idx).process_type, 'carb_only')
        all_res_carb = [all_res_carb; res_segment];
    elseif strcmp(dataset(ds_idx).process_type, 'pulse')
        all_res_pulse = [all_res_pulse; res_segment];
    else
        all_res_diff = [all_res_diff; res_segment];
    end
    
    data_idx = data_idx + n_points;
end

if ~isempty(all_res_carb)
    fprintf('  纯强渗工艺: 噪声=%.2f%% (%d点)\n', std(all_res_carb)*100, length(all_res_carb));
end

if ~isempty(all_res_pulse)
    fprintf('  脉冲工艺: 噪声=%.2f%% (%d点)\n', std(all_res_pulse)*100, length(all_res_pulse));
end

if ~isempty(all_res_diff)
    fprintf('  强渗+扩散: 噪声=%.2f%% (%d点)\n', std(all_res_diff)*100, length(all_res_diff));
end

%% ==================== 完成 ====================
fprintf('\n');
fprintf('========================================================\n');
fprintf('   物理引导去噪完成！\n');
fprintf('========================================================\n');
fprintf('\n');
fprintf('结果总结：\n');
fprintf('  处理数据集: %d组\n', length(dataset_indices));
fprintf('  最优权重比例: α/β = %.3f\n', optimal_ratio);
fprintf('  估计噪声水平: %.2f%% (区间: [%.2f%%, %.2f%%])\n', ...
    final_noise_estimate*100, noise_confidence_interval(1)*100, noise_confidence_interval(2)*100);
fprintf('  数据保真度: RMSE = %.4f%%\n', sqrt(L_curve_data(corner_idx).L_data)*100);
fprintf('  物理一致性: 残差 = %.6f\n', L_curve_data(corner_idx).L_physics);
fprintf('  总耗时: %.1f分钟\n', total_time/60);
fprintf('\n');
fprintf('生成文件：\n');
fprintf('  %s/\n', output_dir);
fprintf('    ├─ final_denoise_comparison.png (3×5布局)\n');
fprintf('    ├─ advanced_noise_analysis_All_Datasets.png (噪声分析)\n');
fprintf('    └─ denoise_results.mat\n');
fprintf('\n');

%% ==================== 保存结果 ====================
save(fullfile(output_dir, 'denoise_results.mat'), ...
    'L_curve_data', 'corner_idx', 'optimal_ratio', 'final_noise_estimate', ...
    'noise_confidence_interval', 'dataset_indices', 'alpha_beta_ratios', 'dataset', ...
    'advanced_noise_results');
fprintf('✓ 结果已保存到: %s/denoise_results.mat\n\n', output_dir);

fprintf('========================================================\n');
fprintf('   谢谢使用！\n');
fprintf('========================================================\n\n');