function plot_advanced_noise_analysis(noise_results, residuals, x_data, y_data, dataset_name)
% PLOT_ADVANCED_NOISE_ANALYSIS - 可视化高级噪声分析结果
%
% 输入:
%   noise_results - advanced_noise_analysis函数的输出结果
%   residuals     - 残差向量
%   x_data        - 自变量数据 (深度)
%   y_data        - 因变量数据 (浓度)
%   dataset_name  - 数据集名称 (用于标题)

    if nargin < 5
        dataset_name = 'Dataset';
    end

    % 创建大图窗
    figure('Position', [100, 100, 1600, 1200], 'Color', 'w');
    sgtitle(sprintf('高级噪声分析: %s', dataset_name), 'FontSize', 16, 'FontWeight', 'bold');

    residuals = residuals(:);
    x_data = x_data(:);
    y_data = y_data(:);
    n = length(residuals);

    %% 子图1: 残差随深度变化 + 趋势线
    subplot(3, 4, 1);
    hold on;
    scatter(x_data, residuals, 50, 'b', 'filled', 'MarkerFaceAlpha', 0.6);

    % 绘制趋势线
    if isfield(noise_results.systematic_bias, 'detected_trend') && ...
       any(noise_results.systematic_bias.detected_trend ~= 0)
        plot(x_data, noise_results.systematic_bias.detected_trend, 'r-', 'LineWidth', 2);
        legend('残差', '系统性趋势', 'Location', 'best');
    else
        legend('残差', 'Location', 'best');
    end

    yline(0, 'k--', 'LineWidth', 1);
    xlabel('深度 (mm)', 'FontSize', 10);
    ylabel('残差', 'FontSize', 10);
    title('(A) 残差 vs 深度', 'FontSize', 11);
    grid on;
    hold off;

    %% 子图2: 残差随浓度变化
    subplot(3, 4, 2);
    scatter(y_data, residuals, 50, 'b', 'filled', 'MarkerFaceAlpha', 0.6);
    xlabel('浓度 (%)', 'FontSize', 10);
    ylabel('残差', 'FontSize', 10);
    title('(B) 残差 vs 浓度', 'FontSize', 11);
    yline(0, 'k--', 'LineWidth', 1);
    grid on;

    %% 子图3: 残差直方图 + 正态拟合
    subplot(3, 4, 3);

    % 使用去趋势后的残差
    if isfield(noise_results.random_noise, 'detrended_residuals')
        residuals_plot = noise_results.random_noise.detrended_residuals;
    else
        residuals_plot = residuals;
    end

    histogram(residuals_plot, min(20, max(5, floor(n/3))), 'Normalization', 'pdf', ...
              'FaceColor', [0.3 0.6 0.9], 'EdgeColor', 'w', 'FaceAlpha', 0.7);
    hold on;

    % 正态分布拟合
    mu = mean(residuals_plot);
    sigma = std(residuals_plot);
    x_fit = linspace(min(residuals_plot), max(residuals_plot), 100);
    y_fit = normpdf(x_fit, mu, sigma);
    plot(x_fit, y_fit, 'r-', 'LineWidth', 2);

    xlabel('去趋势残差', 'FontSize', 10);
    ylabel('概率密度', 'FontSize', 10);
    title('(C) 残差分布', 'FontSize', 11);
    legend('观测值', '正态拟合', 'Location', 'best');
    grid on;
    hold off;

    %% 子图4: Q-Q图
    subplot(3, 4, 4);
    qqplot(residuals_plot);
    title('(D) Q-Q图（正态性检验）', 'FontSize', 11);
    grid on;

    %% 子图5: 自相关函数图
    subplot(3, 4, 5);
    if isfield(noise_results.systematic_bias.autocorrelation, 'acf')
        acf = noise_results.systematic_bias.autocorrelation.acf;
        max_lag = length(acf);
        stem(1:max_lag, acf, 'filled', 'MarkerSize', 6);
        hold on;

        % 95%置信区间
        conf_bound = 1.96 / sqrt(n);
        yline(conf_bound, 'r--', 'LineWidth', 1.5);
        yline(-conf_bound, 'r--', 'LineWidth', 1.5);

        xlabel('滞后阶数', 'FontSize', 10);
        ylabel('自相关系数', 'FontSize', 10);
        title('(E) 自相关函数 (ACF)', 'FontSize', 11);
        ylim([-1, 1]);
        grid on;
        hold off;
    else
        text(0.5, 0.5, '数据不足', 'HorizontalAlignment', 'center', ...
             'FontSize', 12);
        title('(E) 自相关函数 (ACF)', 'FontSize', 11);
    end

    %% 子图6: 游程检验可视化
    subplot(3, 4, 6);
    residuals_binary = residuals > median(residuals);

    % 创建游程可视化
    runs_viz = zeros(size(residuals));
    current_run = 1;
    for i = 2:length(residuals)
        if residuals_binary(i) ~= residuals_binary(i-1)
            current_run = current_run + 1;
        end
        runs_viz(i) = current_run;
    end

    hold on;
    for i = 1:length(residuals)
        if residuals_binary(i)
            plot(i, 1, 'ro', 'MarkerSize', 8, 'MarkerFaceColor', 'r');
        else
            plot(i, 0, 'bo', 'MarkerSize', 8, 'MarkerFaceColor', 'b');
        end
    end

    xlabel('数据点索引', 'FontSize', 10);
    ylabel('高于/低于中位数', 'FontSize', 10);
    yticks([0, 1]);
    yticklabels({'低', '高'});
    title('(F) 游程模式', 'FontSize', 11);

    if isfield(noise_results.systematic_bias.runs_test, 'runs')
        text(0.5, -0.3, sprintf('游程数: %d', noise_results.systematic_bias.runs_test.runs), ...
             'Units', 'normalized', 'HorizontalAlignment', 'center', 'FontSize', 9);
    end
    grid on;
    hold off;

    %% 子图7: 方差分解饼图
    subplot(3, 4, 7);
    if isfield(noise_results.decomposition, 'systematic_variance')
        var_sys = noise_results.decomposition.systematic_variance;
        var_rand = noise_results.decomposition.random_variance;

        if var_sys > 1e-10  % 如果系统性方差显著
            pie_data = [var_sys, var_rand];
            labels = {sprintf('系统性\n%.1f%%', 100*var_sys/(var_sys+var_rand)), ...
                     sprintf('随机\n%.1f%%', 100*var_rand/(var_sys+var_rand))};
            pie(pie_data, labels);
            colormap([0.9 0.3 0.3; 0.3 0.6 0.9]);
        else
            pie_data = [1];
            labels = {'随机噪声\n100%'};
            pie(pie_data, labels);
            colormap([0.3 0.6 0.9]);
        end

        title('(G) 方差分解', 'FontSize', 11);
    end

    %% 子图8: 误差成分对比
    subplot(3, 4, 8);

    error_components = [];
    error_labels = {};

    if isfield(noise_results.decomposition, 'total_std')
        error_components(end+1) = noise_results.decomposition.total_std;
        error_labels{end+1} = '总误差';
    end

    if isfield(noise_results.decomposition, 'systematic_std')
        error_components(end+1) = noise_results.decomposition.systematic_std;
        error_labels{end+1} = '系统性';
    end

    if isfield(noise_results.decomposition, 'random_std')
        error_components(end+1) = noise_results.decomposition.random_std;
        error_labels{end+1} = '随机';
    end

    if ~isempty(error_components)
        bar(error_components, 'FaceColor', [0.4 0.6 0.8]);
        set(gca, 'XTickLabel', error_labels);
        ylabel('标准差', 'FontSize', 10);
        title('(H) 误差成分', 'FontSize', 11);
        grid on;

        % 添加数值标签
        for i = 1:length(error_components)
            text(i, error_components(i), sprintf('%.4f', error_components(i)), ...
                 'HorizontalAlignment', 'center', 'VerticalAlignment', 'bottom', ...
                 'FontSize', 9);
        end
    end

    %% 子图9: 绝对残差随深度变化（检测异方差性）
    subplot(3, 4, 9);
    scatter(x_data, abs(residuals), 50, 'filled', 'MarkerFaceAlpha', 0.6);
    hold on;

    % 添加平滑曲线
    if n >= 5
        try
            [x_sorted, idx] = sort(x_data);
            abs_res_sorted = abs(residuals(idx));
            smoothed = smooth(abs_res_sorted, min(5, floor(n/3)));
            plot(x_sorted, smoothed, 'r-', 'LineWidth', 2);
        catch
            % 如果smooth函数不可用，使用简单的移动平均
        end
    end

    xlabel('深度 (mm)', 'FontSize', 10);
    ylabel('|残差|', 'FontSize', 10);
    title('(I) 绝对残差 vs 深度', 'FontSize', 11);
    grid on;
    hold off;

    %% 子图10: 统计摘要文本
    subplot(3, 4, 10);
    axis off;

    summary_text = {};
    summary_text{end+1} = '\bf统计摘要:';
    summary_text{end+1} = '';

    if isfield(noise_results.total_error, 'rmse')
        summary_text{end+1} = sprintf('总RMSE: %.5f', noise_results.total_error.rmse);
    end

    if isfield(noise_results.random_noise, 'robust_std')
        summary_text{end+1} = sprintf('随机噪声 (σ): %.5f', noise_results.random_noise.robust_std);
    end

    if isfield(noise_results.diagnosis, 'noise_level_percentage')
        summary_text{end+1} = sprintf('噪声水平: %.2f%%', noise_results.diagnosis.noise_level_percentage);
    end

    summary_text{end+1} = '';
    summary_text{end+1} = '\bf系统性偏差检测:';

    if isfield(noise_results.systematic_bias, 'trend_type')
        trend_status = noise_results.systematic_bias.trend_type;
        if strcmp(trend_status, 'none')
            summary_text{end+1} = '✓ 无显著趋势';
        else
            summary_text{end+1} = sprintf('✗ 检测到%s趋势', trend_status);
        end
    end

    if isfield(noise_results.systematic_bias.runs_test, 'is_random')
        if noise_results.systematic_bias.runs_test.is_random
            summary_text{end+1} = '✓ 游程检验: 随机';
        else
            summary_text{end+1} = '✗ 游程检验: 非随机';
        end
    end

    if isfield(noise_results.systematic_bias.autocorrelation, 'is_independent')
        if noise_results.systematic_bias.autocorrelation.is_independent
            summary_text{end+1} = '✓ 无自相关';
        else
            summary_text{end+1} = '✗ 存在自相关';
        end
    end

    summary_text{end+1} = '';
    summary_text{end+1} = '\bf正态性检验:';

    if isfield(noise_results.random_noise.normality, 'is_normal')
        if noise_results.random_noise.normality.is_normal
            summary_text{end+1} = '✓ 正态分布';
        else
            summary_text{end+1} = '✗ 非正态分布';
        end
    end

    if isfield(noise_results.random_noise.normality, 'skewness')
        summary_text{end+1} = sprintf('  偏度: %.3f', noise_results.random_noise.normality.skewness);
    end

    if isfield(noise_results.random_noise.normality, 'kurtosis')
        summary_text{end+1} = sprintf('  峰度: %.3f', noise_results.random_noise.normality.kurtosis);
    end

    % 显示文本
    text(0.05, 0.95, summary_text, 'Units', 'normalized', ...
         'VerticalAlignment', 'top', 'FontSize', 9, 'Interpreter', 'tex');
    title('(J) 统计摘要', 'FontSize', 11);

    %% 子图11: 诊断结果
    subplot(3, 4, 11);
    axis off;

    diag_text = {};
    diag_text{end+1} = '\bf诊断结果:';
    diag_text{end+1} = '';

    if isfield(noise_results.diagnosis, 'has_systematic_bias')
        if noise_results.diagnosis.has_systematic_bias
            diag_text{end+1} = '⚠ \bf检测到系统性偏差';
            if ~isempty(noise_results.diagnosis.bias_sources)
                diag_text{end+1} = '';
                diag_text{end+1} = '来源:';
                for i = 1:length(noise_results.diagnosis.bias_sources)
                    diag_text{end+1} = sprintf('  • %s', noise_results.diagnosis.bias_sources{i});
                end
            end
        else
            diag_text{end+1} = '✓ \bf无明显系统性偏差';
        end
    end

    diag_text{end+1} = '';

    if isfield(noise_results.diagnosis, 'noise_quality')
        quality = noise_results.diagnosis.noise_quality;
        if strcmp(quality, 'good')
            diag_text{end+1} = '✓ 噪声质量: 良好';
        elseif strcmp(quality, 'non-normal')
            diag_text{end+1} = '⚠ 噪声质量: 非正态';
        else
            diag_text{end+1} = sprintf('噪声质量: %s', quality);
        end
    end

    if isfield(noise_results.systematic_bias.heteroscedasticity, 'is_homoscedastic')
        if noise_results.systematic_bias.heteroscedasticity.is_homoscedastic
            diag_text{end+1} = '✓ 同方差性';
        else
            diag_text{end+1} = '⚠ 异方差性';
        end
    end

    if isfield(noise_results.random_noise.outliers, 'percentage')
        outlier_pct = noise_results.random_noise.outliers.percentage;
        if outlier_pct < 5
            diag_text{end+1} = sprintf('✓ 离群值: %.1f%%', outlier_pct);
        else
            diag_text{end+1} = sprintf('⚠ 离群值: %.1f%%', outlier_pct);
        end
    end

    text(0.05, 0.95, diag_text, 'Units', 'normalized', ...
         'VerticalAlignment', 'top', 'FontSize', 9, 'Interpreter', 'tex');
    title('(K) 诊断结果', 'FontSize', 11);

    %% 子图12: 改进建议
    subplot(3, 4, 12);
    axis off;

    rec_text = {};
    rec_text{end+1} = '\bf改进建议:';
    rec_text{end+1} = '';

    if isfield(noise_results, 'recommendations') && ~isempty(noise_results.recommendations)
        for i = 1:min(8, length(noise_results.recommendations))  % 最多显示8条
            rec_text{end+1} = sprintf('%d. %s', i, noise_results.recommendations{i});
            rec_text{end+1} = '';
        end
    else
        rec_text{end+1} = '✓ 当前模型表现良好';
        rec_text{end+1} = '  无需特别改进';
    end

    text(0.05, 0.95, rec_text, 'Units', 'normalized', ...
         'VerticalAlignment', 'top', 'FontSize', 8, 'Interpreter', 'tex');
    title('(L) 改进建议', 'FontSize', 11);

    % 保存图形
    saveas(gcf, sprintf('denoise_results/advanced_noise_analysis_%s.png', ...
           strrep(dataset_name, ' ', '_')));
end
