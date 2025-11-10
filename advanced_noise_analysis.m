function results = advanced_noise_analysis(residuals, x_data, y_data, dataset_info)
% ADVANCED_NOISE_ANALYSIS - 高级噪声分析：区分系统性偏差和随机噪声
%
% 输入:
%   residuals    - 残差向量 (观测值 - 拟合值)
%   x_data       - 自变量数据 (深度)
%   y_data       - 因变量数据 (浓度)
%   dataset_info - 数据集信息结构 (可选)
%
% 输出:
%   results - 结构体包含:
%       .total_error        - 总误差统计
%       .systematic_bias    - 系统性偏差分析
%       .random_noise       - 随机噪声估计
%       .decomposition      - 误差分解结果
%       .statistical_tests  - 各种统计检验
%       .recommendations    - 改进建议

    %% 初始化结果结构
    results = struct();

    % 数据预处理
    residuals = residuals(:);
    x_data = x_data(:);
    y_data = y_data(:);
    n = length(residuals);

    if n < 3
        warning('数据点太少，无法进行可靠的噪声分析');
        results.error = '数据不足';
        return;
    end

    %% ========== 第一部分：总误差统计 ==========
    fprintf('\n========== 噪声分析开始 ==========\n');

    results.total_error.mean = mean(residuals);
    results.total_error.std = std(residuals);
    results.total_error.variance = var(residuals);
    results.total_error.median = median(residuals);
    results.total_error.mad = median(abs(residuals - median(residuals))) * 1.4826;  % MAD估计器
    results.total_error.rmse = sqrt(mean(residuals.^2));
    results.total_error.max_error = max(abs(residuals));
    results.total_error.iqr = iqr(residuals);

    fprintf('总误差统计:\n');
    fprintf('  均值 (Mean): %.6f\n', results.total_error.mean);
    fprintf('  标准差 (Std): %.6f\n', results.total_error.std);
    fprintf('  RMSE: %.6f\n', results.total_error.rmse);
    fprintf('  MAD估计: %.6f\n', results.total_error.mad);

    %% ========== 第二部分：系统性偏差检测 ==========
    fprintf('\n----- 系统性偏差检测 -----\n');

    % 2.1 趋势分析 - 使用多项式拟合检测系统性趋势
    try
        % 一次趋势（线性）
        p1 = polyfit(x_data, residuals, 1);
        linear_trend = polyval(p1, x_data);
        linear_trend_strength = std(linear_trend) / std(residuals);

        % 二次趋势（抛物线）
        if n >= 5
            p2 = polyfit(x_data, residuals, 2);
            quad_trend = polyval(p2, x_data);
            quad_trend_strength = std(quad_trend) / std(residuals);
        else
            p2 = [0 p1];
            quad_trend = linear_trend;
            quad_trend_strength = linear_trend_strength;
        end

        % F检验：检验趋势是否显著
        residuals_detrended_linear = residuals - linear_trend;
        residuals_detrended_quad = residuals - quad_trend;

        ss_total = sum((residuals - mean(residuals)).^2);
        ss_linear = sum((residuals - linear_trend).^2);
        ss_quad = sum((residuals - quad_trend).^2);

        % 线性趋势F检验
        if ss_total > 0
            f_stat_linear = ((ss_total - ss_linear) / 1) / (ss_linear / (n-2));
            p_value_linear = 1 - fcdf(f_stat_linear, 1, n-2);
        else
            f_stat_linear = 0;
            p_value_linear = 1;
        end

        % 二次趋势F检验
        if n >= 5 && ss_total > 0
            f_stat_quad = ((ss_total - ss_quad) / 2) / (ss_quad / (n-3));
            p_value_quad = 1 - fcdf(f_stat_quad, 2, n-3);
        else
            f_stat_quad = 0;
            p_value_quad = 1;
        end

        results.systematic_bias.linear_trend = p1;
        results.systematic_bias.quad_trend = p2;
        results.systematic_bias.linear_trend_strength = linear_trend_strength;
        results.systematic_bias.quad_trend_strength = quad_trend_strength;
        results.systematic_bias.linear_p_value = p_value_linear;
        results.systematic_bias.quad_p_value = p_value_quad;

        % 判断是否存在显著趋势
        has_linear_trend = p_value_linear < 0.05;
        has_quad_trend = p_value_quad < 0.05;

        fprintf('趋势检测:\n');
        fprintf('  线性趋势强度: %.4f (p=%.4f) %s\n', linear_trend_strength, ...
                p_value_linear, ternary(has_linear_trend, '[显著]', ''));
        fprintf('  二次趋势强度: %.4f (p=%.4f) %s\n', quad_trend_strength, ...
                p_value_quad, ternary(has_quad_trend, '[显著]', ''));

        % 选择最优去趋势方法
        if has_quad_trend && quad_trend_strength > linear_trend_strength * 1.2
            best_trend = quad_trend;
            trend_type = 'quadratic';
            fprintf('  检测到二次趋势\n');
        elseif has_linear_trend
            best_trend = linear_trend;
            trend_type = 'linear';
            fprintf('  检测到线性趋势\n');
        else
            best_trend = zeros(size(residuals));
            trend_type = 'none';
            fprintf('  未检测到显著趋势\n');
        end

        results.systematic_bias.detected_trend = best_trend;
        results.systematic_bias.trend_type = trend_type;

    catch ME
        warning('趋势分析失败: %s', ME.message);
        best_trend = zeros(size(residuals));
        trend_type = 'none';
        results.systematic_bias.trend_type = 'error';
    end

    % 2.2 游程检验 (Runs Test) - 检测随机性
    try
        residuals_binary = residuals > median(residuals);
        runs = 1 + sum(abs(diff(residuals_binary)));
        n1 = sum(residuals_binary);
        n2 = n - n1;

        if n1 > 0 && n2 > 0
            % 期望游程数
            mu_runs = 1 + (2 * n1 * n2) / n;
            % 游程数方差
            sigma_runs_sq = (2 * n1 * n2 * (2 * n1 * n2 - n)) / (n^2 * (n - 1));
            sigma_runs = sqrt(sigma_runs_sq);

            % Z统计量
            z_runs = (runs - mu_runs) / sigma_runs;
            p_runs = 2 * (1 - normcdf(abs(z_runs)));

            results.systematic_bias.runs_test.runs = runs;
            results.systematic_bias.runs_test.expected_runs = mu_runs;
            results.systematic_bias.runs_test.z_statistic = z_runs;
            results.systematic_bias.runs_test.p_value = p_runs;
            results.systematic_bias.runs_test.is_random = p_runs > 0.05;

            fprintf('游程检验 (Runs Test):\n');
            fprintf('  观察游程数: %d, 期望: %.1f\n', runs, mu_runs);
            fprintf('  Z统计量: %.3f, p值: %.4f %s\n', z_runs, p_runs, ...
                    ternary(p_runs > 0.05, '[随机]', '[非随机]'));
        else
            results.systematic_bias.runs_test.error = '所有残差同号';
            fprintf('游程检验: 无法执行（所有残差同号）\n');
        end
    catch ME
        warning('游程检验失败: %s', ME.message);
        results.systematic_bias.runs_test.error = ME.message;
    end

    % 2.3 自相关分析 - 检测残差之间的相关性
    try
        if n >= 10
            max_lag = min(floor(n/3), 10);
            acf_values = zeros(max_lag, 1);

            for lag = 1:max_lag
                acf_values(lag) = corr(residuals(1:end-lag), residuals(lag+1:end));
            end

            % Ljung-Box检验 - 检验自相关是否显著
            Q_stat = n * (n + 2) * sum(acf_values.^2 ./ (n - (1:max_lag)'));
            p_lb = 1 - chi2cdf(Q_stat, max_lag);

            results.systematic_bias.autocorrelation.acf = acf_values;
            results.systematic_bias.autocorrelation.max_lag = max_lag;
            results.systematic_bias.autocorrelation.ljung_box_Q = Q_stat;
            results.systematic_bias.autocorrelation.ljung_box_p = p_lb;
            results.systematic_bias.autocorrelation.is_independent = p_lb > 0.05;

            fprintf('自相关分析:\n');
            fprintf('  最大滞后: %d\n', max_lag);
            fprintf('  Ljung-Box Q统计量: %.3f, p值: %.4f %s\n', Q_stat, p_lb, ...
                    ternary(p_lb > 0.05, '[独立]', '[相关]'));

            % 显著自相关的滞后阶数
            significant_lags = find(abs(acf_values) > 1.96/sqrt(n));
            if ~isempty(significant_lags)
                fprintf('  显著自相关滞后: %s\n', mat2str(significant_lags'));
            end
        else
            results.systematic_bias.autocorrelation.error = '数据点太少';
            fprintf('自相关分析: 数据点不足\n');
        end
    catch ME
        warning('自相关分析失败: %s', ME.message);
        results.systematic_bias.autocorrelation.error = ME.message;
    end

    % 2.4 空间相关性 - 残差与自变量的关系
    try
        % 残差与深度的相关性
        [rho_x, p_x] = corr(x_data, residuals, 'Type', 'Spearman');
        results.systematic_bias.spatial_correlation.depth_correlation = rho_x;
        results.systematic_bias.spatial_correlation.depth_p_value = p_x;

        % 残差与浓度的相关性
        [rho_y, p_y] = corr(y_data, residuals, 'Type', 'Spearman');
        results.systematic_bias.spatial_correlation.concentration_correlation = rho_y;
        results.systematic_bias.spatial_correlation.concentration_p_value = p_y;

        fprintf('空间相关性 (Spearman):\n');
        fprintf('  残差 vs 深度: ρ=%.4f, p=%.4f %s\n', rho_x, p_x, ...
                ternary(abs(rho_x) > 0.3 && p_x < 0.05, '[显著]', ''));
        fprintf('  残差 vs 浓度: ρ=%.4f, p=%.4f %s\n', rho_y, p_y, ...
                ternary(abs(rho_y) > 0.3 && p_y < 0.05, '[显著]', ''));
    catch ME
        warning('空间相关性分析失败: %s', ME.message);
        results.systematic_bias.spatial_correlation.error = ME.message;
    end

    % 2.5 异方差性检验 (Heteroscedasticity) - White检验的简化版本
    try
        % 将数据分成三组，检验方差是否相等
        n_third = floor(n/3);
        if n_third >= 3
            group1 = residuals(1:n_third);
            group2 = residuals(n_third+1:2*n_third);
            group3 = residuals(2*n_third+1:end);

            % Levene检验
            var1 = var(group1);
            var2 = var(group2);
            var3 = var(group3);

            % Bartlett检验统计量的简化版
            var_pooled = (var1 + var2 + var3) / 3;
            max_var_ratio = max([var1, var2, var3]) / min([var1, var2, var3]);

            results.systematic_bias.heteroscedasticity.var_ratio = max_var_ratio;
            results.systematic_bias.heteroscedasticity.is_homoscedastic = max_var_ratio < 4;

            fprintf('异方差性检验:\n');
            fprintf('  最大/最小方差比: %.2f %s\n', max_var_ratio, ...
                    ternary(max_var_ratio < 4, '[同方差]', '[异方差]'));
        else
            results.systematic_bias.heteroscedasticity.error = '数据点太少';
        end
    catch ME
        warning('异方差性检验失败: %s', ME.message);
        results.systematic_bias.heteroscedasticity.error = ME.message;
    end

    %% ========== 第三部分：随机噪声估计 ==========
    fprintf('\n----- 随机噪声估计 -----\n');

    % 去除系统性偏差后的残差
    residuals_detrended = residuals - best_trend;

    results.random_noise.detrended_residuals = residuals_detrended;
    results.random_noise.mean = mean(residuals_detrended);
    results.random_noise.std = std(residuals_detrended);
    results.random_noise.variance = var(residuals_detrended);
    results.random_noise.mad = median(abs(residuals_detrended - median(residuals_detrended))) * 1.4826;
    results.random_noise.rmse = sqrt(mean(residuals_detrended.^2));

    % 使用稳健估计器
    results.random_noise.robust_std = results.random_noise.mad;  % MAD更稳健

    fprintf('去趋势后的随机噪声:\n');
    fprintf('  均值: %.6f\n', results.random_noise.mean);
    fprintf('  标准差: %.6f\n', results.random_noise.std);
    fprintf('  稳健估计 (MAD): %.6f\n', results.random_noise.robust_std);

    % 3.1 正态性检验
    try
        % Kolmogorov-Smirnov检验
        [h_ks, p_ks] = kstest(residuals_detrended / std(residuals_detrended));

        % Shapiro-Wilk检验的近似 (Anderson-Darling检验)
        residuals_sorted = sort(residuals_detrended);
        z = (residuals_sorted - mean(residuals_detrended)) / std(residuals_detrended);

        % Jarque-Bera检验
        skewness_val = skewness(residuals_detrended);
        kurtosis_val = kurtosis(residuals_detrended);
        jb_stat = n * (skewness_val^2 / 6 + (kurtosis_val - 3)^2 / 24);
        p_jb = 1 - chi2cdf(jb_stat, 2);

        results.random_noise.normality.ks_test.h = h_ks;
        results.random_noise.normality.ks_test.p_value = p_ks;
        results.random_noise.normality.jb_test.statistic = jb_stat;
        results.random_noise.normality.jb_test.p_value = p_jb;
        results.random_noise.normality.skewness = skewness_val;
        results.random_noise.normality.kurtosis = kurtosis_val;
        results.random_noise.normality.is_normal = (p_ks > 0.05) && (p_jb > 0.05);

        fprintf('正态性检验:\n');
        fprintf('  KS检验: p=%.4f %s\n', p_ks, ternary(p_ks > 0.05, '[正态]', '[非正态]'));
        fprintf('  JB检验: p=%.4f %s\n', p_jb, ternary(p_jb > 0.05, '[正态]', '[非正态]'));
        fprintf('  偏度: %.4f, 峰度: %.4f\n', skewness_val, kurtosis_val);
    catch ME
        warning('正态性检验失败: %s', ME.message);
        results.random_noise.normality.error = ME.message;
    end

    % 3.2 离群值检测 (使用MAD方法)
    try
        mad_threshold = 3;  % 3个MAD
        outlier_threshold = median(residuals_detrended) + mad_threshold * results.random_noise.mad;
        outliers = abs(residuals_detrended - median(residuals_detrended)) > mad_threshold * results.random_noise.mad;

        results.random_noise.outliers.indices = find(outliers);
        results.random_noise.outliers.count = sum(outliers);
        results.random_noise.outliers.percentage = 100 * sum(outliers) / n;
        results.random_noise.outliers.threshold = mad_threshold;

        if sum(outliers) > 0
            fprintf('离群值检测 (%.0f×MAD):\n', mad_threshold);
            fprintf('  检测到 %d 个离群值 (%.1f%%)\n', sum(outliers), ...
                    100*sum(outliers)/n);
        end
    catch ME
        warning('离群值检测失败: %s', ME.message);
        results.random_noise.outliers.error = ME.message;
    end

    %% ========== 第四部分：误差分解 ==========
    fprintf('\n----- 误差分解 -----\n');

    % 总方差分解
    var_total = var(residuals);
    var_systematic = var(best_trend);
    var_random = var(residuals_detrended);

    % 方差守恒性检查（应该近似相等，但由于协方差可能不完全相等）
    var_sum = var_systematic + var_random;

    results.decomposition.total_variance = var_total;
    results.decomposition.systematic_variance = var_systematic;
    results.decomposition.random_variance = var_random;
    results.decomposition.systematic_percentage = 100 * var_systematic / var_total;
    results.decomposition.random_percentage = 100 * var_random / var_total;

    % 标准差分解（近似）
    results.decomposition.total_std = sqrt(var_total);
    results.decomposition.systematic_std = sqrt(var_systematic);
    results.decomposition.random_std = sqrt(var_random);

    fprintf('方差分解:\n');
    fprintf('  总方差: %.6f (σ=%.6f)\n', var_total, sqrt(var_total));
    fprintf('  系统性方差: %.6f (%.1f%%, σ=%.6f)\n', var_systematic, ...
            100*var_systematic/var_total, sqrt(var_systematic));
    fprintf('  随机方差: %.6f (%.1f%%, σ=%.6f)\n', var_random, ...
            100*var_random/var_total, sqrt(var_random));

    % 信噪比
    if var_random > 0
        snr = 10 * log10(var(y_data) / var_random);
        results.decomposition.snr_db = snr;
        fprintf('  信噪比 (SNR): %.2f dB\n', snr);
    end

    %% ========== 第五部分：综合诊断和建议 ==========
    fprintf('\n----- 综合诊断 -----\n');

    results.diagnosis.has_systematic_bias = false;
    results.diagnosis.bias_sources = {};
    results.diagnosis.noise_quality = 'unknown';

    % 检查各种系统性偏差指标
    if isfield(results.systematic_bias, 'linear_p_value') && results.systematic_bias.linear_p_value < 0.05
        results.diagnosis.has_systematic_bias = true;
        results.diagnosis.bias_sources{end+1} = '空间趋势';
        fprintf('⚠ 检测到空间趋势（线性或非线性）\n');
    end

    if isfield(results.systematic_bias.runs_test, 'is_random') && ~results.systematic_bias.runs_test.is_random
        results.diagnosis.has_systematic_bias = true;
        results.diagnosis.bias_sources{end+1} = '非随机模式';
        fprintf('⚠ 残差不随机（游程检验）\n');
    end

    if isfield(results.systematic_bias.autocorrelation, 'is_independent') && ~results.systematic_bias.autocorrelation.is_independent
        results.diagnosis.has_systematic_bias = true;
        results.diagnosis.bias_sources{end+1} = '自相关';
        fprintf('⚠ 残差存在自相关\n');
    end

    if isfield(results.systematic_bias.spatial_correlation, 'depth_p_value')
        if results.systematic_bias.spatial_correlation.depth_p_value < 0.05 && ...
           abs(results.systematic_bias.spatial_correlation.depth_correlation) > 0.3
            results.diagnosis.has_systematic_bias = true;
            results.diagnosis.bias_sources{end+1} = '深度相关性';
            fprintf('⚠ 残差与深度存在显著相关\n');
        end
    end

    % 噪声质量评估
    if isfield(results.random_noise.normality, 'is_normal')
        if results.random_noise.normality.is_normal
            results.diagnosis.noise_quality = 'good';
            fprintf('✓ 随机噪声呈正态分布\n');
        else
            results.diagnosis.noise_quality = 'non-normal';
            fprintf('⚠ 随机噪声不呈正态分布\n');
        end
    end

    % 异方差性
    if isfield(results.systematic_bias.heteroscedasticity, 'is_homoscedastic') && ...
       ~results.systematic_bias.heteroscedasticity.is_homoscedastic
        fprintf('⚠ 检测到异方差性\n');
    end

    % 离群值
    if isfield(results.random_noise.outliers, 'percentage') && ...
       results.random_noise.outliers.percentage > 5
        fprintf('⚠ 离群值比例较高 (%.1f%%)\n', results.random_noise.outliers.percentage);
    end

    %% ========== 改进建议 ==========
    fprintf('\n----- 改进建议 -----\n');
    results.recommendations = {};

    if results.diagnosis.has_systematic_bias
        fprintf('建议:\n');

        if ismember('空间趋势', results.diagnosis.bias_sources)
            results.recommendations{end+1} = '考虑添加更多物理约束或使用非线性模型';
            fprintf('  • 考虑添加更多物理约束或使用非线性模型\n');
        end

        if ismember('自相关', results.diagnosis.bias_sources)
            results.recommendations{end+1} = '使用时间序列模型或考虑数据的顺序依赖性';
            fprintf('  • 使用时间序列模型或考虑数据的顺序依赖性\n');
        end

        if isfield(results.systematic_bias.heteroscedasticity, 'is_homoscedastic') && ...
           ~results.systematic_bias.heteroscedasticity.is_homoscedastic
            results.recommendations{end+1} = '使用加权最小二乘或变换数据以稳定方差';
            fprintf('  • 使用加权最小二乘或变换数据以稳定方差\n');
        end
    else
        fprintf('✓ 未检测到明显的系统性偏差\n');
        results.recommendations{end+1} = '当前模型拟合良好，主要为随机噪声';
    end

    % 噪声水平评估
    noise_level_pct = 100 * results.random_noise.robust_std / mean(abs(y_data));
    results.diagnosis.noise_level_percentage = noise_level_pct;

    if noise_level_pct < 2
        fprintf('✓ 噪声水平很低 (<2%%)\n');
    elseif noise_level_pct < 5
        fprintf('✓ 噪声水平良好 (2-5%%)\n');
    elseif noise_level_pct < 10
        fprintf('⚠ 噪声水平中等 (5-10%%)\n');
    else
        fprintf('⚠ 噪声水平较高 (>10%%)\n');
        results.recommendations{end+1} = '考虑改进实验测量精度或使用更强的正则化';
    end

    fprintf('\n========== 噪声分析完成 ==========\n\n');

end

%% 辅助函数：三元运算符模拟
function result = ternary(condition, true_val, false_val)
    if condition
        result = true_val;
    else
        result = false_val;
    end
end
