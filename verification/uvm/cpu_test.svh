package cpu_tests;
    import uvm_pkg::*;

    class cpu_case extends uvm_sequence_item;
        `uvm_object_utils(cpu_case)
        string op;
        int unsigned number, a, b, initial_word, final_word, kind, addr, mask, count;
        bit [31:0] rom[12], pcs[12], dest[12], values[12];
        function new(string name="cpu_case"); super.new(name); endfunction
    endclass

    class program_sequence extends uvm_sequence #(cpu_case);
        `uvm_object_utils(program_sequence)
        int total;
        function new(string name="program_sequence"); super.new(name); endfunction
        task body();
            int fd, rc;
            cpu_case c;
            string extra;
            fd = $fopen("vectors.txt","r");
            if (!fd) `uvm_fatal("INPUT","Cannot open vectors.txt")
            rc = $fscanf(fd,"%d",total);
            if (rc!=1 || total<=0) `uvm_fatal("INPUT","Invalid case count")
            repeat(total) begin
                c=new();
                rc=$fscanf(fd,"%s %h %h %h %h %h %h %h %h %h",c.op,c.number,c.a,c.b,
                    c.initial_word,c.final_word,c.kind,c.addr,c.mask,c.count);
                if (rc!=10 || c.count>12) `uvm_fatal("INPUT","Invalid case header")
                foreach(c.rom[i]) begin
                    rc=$fscanf(fd,"%h",c.rom[i]);
                    if (rc!=1) `uvm_fatal("INPUT","Missing instruction")
                end
                for(int i=0;i<c.count;i++) begin
                    rc=$fscanf(fd,"%h %h %h",c.pcs[i],c.dest[i],c.values[i]);
                    if (rc!=3) `uvm_fatal("INPUT","Missing expected write")
                end
                start_item(c);
                finish_item(c);
            end
            if ($fscanf(fd,"%s",extra)==1) `uvm_fatal("INPUT","Unexpected trailing case")
            $fclose(fd);
        endtask
    endclass

    class cpu_driver extends uvm_driver #(cpu_case);
        `uvm_component_utils(cpu_driver)
        virtual cpu_bus bus;
        uvm_analysis_port #(cpu_case) expected;
        function new(string name, uvm_component parent);
            super.new(name,parent); expected=new("expected",this);
        endfunction
        task run_phase(uvm_phase phase);
            forever begin
                seq_item_port.get_next_item(req);
                @(negedge bus.clk); #1;
                bus.reset=1;
                bus.install=1;
                foreach(req.rom[i]) bus.rom[i]=req.rom[i];
                bus.initial_word=req.initial_word;
                expected.write(req);
                repeat(3) @(negedge bus.clk); #1;
                bus.install=0;
                bus.reset=0;
                // 普通指令和多周期除法都在这个窗口内完成，程序末尾停在原地跳转。
                repeat(100) @(negedge bus.clk); #1;
                bus.collect=1;
                @(negedge bus.clk); #1;
                bus.collect=0;
                seq_item_port.item_done();
            end
        endtask
    endclass

    class observation extends uvm_object;
        int writes, loads, stores, end_visits;
        int fp_starts, fp_completions, hold_errors;
        bit bad_control;
        logic [31:0] pc[12], data[12], addr, store_data, final_word, left_word, right_word, regs[32];
        logic [4:0] rd[12];
        logic [3:0] lanes;
        function new(); super.new("observation"); endfunction
    endclass

    class cpu_monitor extends uvm_monitor;
        `uvm_component_utils(cpu_monitor)
        virtual cpu_bus bus;
        uvm_analysis_port #(observation) actual;
        function new(string name,uvm_component parent);
            super.new(name,parent); actual=new("actual",this);
        endfunction
        task run_phase(uvm_phase phase);
            observation o;
            bit check_hold;
            logic [95:0] held_pipeline;
            o=new();
            forever begin
                @(posedge bus.clk);
                if(bus.reset) begin
                    o=new();
                    check_hold=0;
                end
                else begin
                    // 执行级请求暂停后，下个上升沿之前仍应是同一条指令。
                    if(check_hold && {bus.pc,bus.decode_word,bus.exec_pc} !== held_pipeline)
                        o.hold_errors++;
                    check_hold=bus.exec_wait;
                    held_pipeline={bus.pc,bus.decode_word,bus.exec_pc};
                    if($isunknown({bus.fp_start,bus.fp_done,bus.exec_wait})) o.bad_control=1;
                    if(bus.fp_start) o.fp_starts++;
                    if(bus.fp_done) o.fp_completions++;
                    if ($isunknown({bus.pc,bus.wb,bus.load_en,bus.store_en}) || bus.pc[1:0]!=0)
                        o.bad_control=1;
                    if(bus.wb && $isunknown(bus.rd)) o.bad_control=1;
                    if(bus.wb && bus.rd!=0) begin
                        if(o.writes<12) begin
                            o.pc[o.writes]=bus.wb_pc;
                            o.rd[o.writes]=bus.rd;
                            o.data[o.writes]=bus.wb_value;
                        end
                        o.writes++;
                    end
                    if(bus.load_en || bus.store_en) o.addr=bus.addr;
                    if(bus.load_en) o.loads++;
                    if(bus.store_en) begin
                        o.stores++;
                        o.lanes=bus.lanes;
                        o.store_data=bus.store_data;
                    end
                    if(bus.at_end) o.end_visits++;
                    if(bus.collect) begin
                        o.final_word=bus.word_at_base;
                        o.left_word=bus.word_before;
                        o.right_word=bus.word_after;
                        foreach(o.regs[i]) o.regs[i]=bus.regs[i];
                        actual.write(o);
                    end
                end
            end
        endtask
    endclass

    `uvm_analysis_imp_decl(_expected)
    `uvm_analysis_imp_decl(_actual)
    class cpu_scoreboard extends uvm_scoreboard;
        `uvm_component_utils(cpu_scoreboard)
        uvm_analysis_imp_expected #(cpu_case,cpu_scoreboard) expected_in;
        uvm_analysis_imp_actual #(observation,cpu_scoreboard) actual_in;
        cpu_case c;
        int checked, failed;
        int cases_by_op[string], failures_by_op[string];
        function new(string name,uvm_component parent);
            super.new(name,parent);
            expected_in=new("expected_in",this); actual_in=new("actual_in",this);
        endfunction
        function void write_expected(cpu_case item);
            if(c!=null) `uvm_fatal("SYNC","Previous case has no observation")
            c=item;
        endfunction
        function void write_actual(observation o);
            string why, details;
            bit [31:0] last_value[32], used;
            int expected_fp;
            if(c==null) `uvm_fatal("SYNC","Missing expected case")
            if(o.bad_control || o.end_visits<2)
                why=$sformatf("invalid_control=%0d terminal_visits=%0d",o.bad_control,o.end_visits);
            // 两个直线执行位置可能装入浮点指令，各自应当只启动和完成一次。
            if(c.rom[7][6:0]==7'h53) expected_fp++;
            if(c.rom[8][6:0]==7'h53) expected_fp++;
            if(o.fp_starts!=expected_fp || o.fp_completions!=expected_fp || o.hold_errors!=0)
                why={why,$sformatf(" fp expected=%0d starts=%0d completions=%0d hold_errors=%0d",
                      expected_fp,o.fp_starts,o.fp_completions,o.hold_errors)};
            if(o.writes!=c.count)
                why={why,$sformatf(" writes expected=%0d actual=%0d",c.count,o.writes)};
            for(int i=0;i<c.count;i++) begin
                if(o.pc[i]!==c.pcs[i] || o.rd[i]!==c.dest[i] || o.data[i]!==c.values[i])
                    why={why,$sformatf(" write[%0d] expected PC=%h x%0d=%h actual PC=%h x%0d=%h",
                          i,c.pcs[i],c.dest[i],c.values[i],o.pc[i],o.rd[i],o.data[i])};
                used[c.dest[i]]=1;
                last_value[c.dest[i]]=c.values[i];
            end
            foreach(last_value[i]) if(used[i] && o.regs[i]!==last_value[i])
                why={why,$sformatf(" final x%0d expected=%h actual=%h",i,last_value[i],o.regs[i])};
            if(o.loads!=(c.kind==1) || o.stores!=(c.kind==2) || (c.kind!=0 && o.addr!==c.addr))
                why={why,$sformatf(" memory kind=%0d reads=%0d stores=%0d expected_addr=%h actual_addr=%h",
                     c.kind,o.loads,o.stores,c.addr,o.addr)};
            if(c.kind==2 && (o.lanes!==c.mask || o.store_data!==c.b))
                why={why,$sformatf(" store mask=%h/%h data=%h/%h",c.mask,o.lanes,c.b,o.store_data)};
            if(o.final_word!==c.final_word || o.left_word!==32'h12345678 || o.right_word!==32'h87654321)
                why={why,$sformatf(" RAM expected=%h actual=%h neighbors=%h,%h",c.final_word,o.final_word,o.left_word,o.right_word)};
            details=$sformatf("%s #%0d PC=1c insn=%08h x1=%08h x2=%08h",c.op,c.number,c.rom[7],c.a,c.b);
            checked++; cases_by_op[c.op]++;
            if(why!="") begin
                failed++; failures_by_op[c.op]++;
                `uvm_error("CASE_FAIL",{details," ",why})
            end else begin
                `uvm_info("CASE_PASS",details,UVM_LOW)
            end
            c=null;
        endfunction
    endclass

    class cpu_test extends uvm_test;
        `uvm_component_utils(cpu_test)
        uvm_sequencer #(cpu_case) seqr;
        cpu_driver driver;
        cpu_monitor monitor;
        cpu_scoreboard sb;
        function new(string name,uvm_component parent); super.new(name,parent); endfunction
        function void build_phase(uvm_phase phase);
            virtual cpu_bus bus;
            if(!uvm_config_db#(virtual cpu_bus)::get(this,"","bus",bus)) `uvm_fatal("BUS","Missing cpu_bus")
            seqr=new("seqr",this);
            driver=new("driver",this); driver.bus=bus;
            monitor=new("monitor",this); monitor.bus=bus;
            sb=new("scoreboard",this);
        endfunction
        function void connect_phase(uvm_phase phase);
            driver.seq_item_port.connect(seqr.seq_item_export);
            driver.expected.connect(sb.expected_in);
            monitor.actual.connect(sb.actual_in);
        endfunction
        task run_phase(uvm_phase phase);
            program_sequence seq;
            phase.raise_objection(this);
            seq=new(); seq.start(seqr);
            if(sb.c!=null || seq.total!=sb.checked) `uvm_fatal("SYNC","Incomplete run")
            foreach(sb.cases_by_op[op]) begin
                `uvm_info("INSTRUCTION",$sformatf("%s cases=%0d passed=%0d failed=%0d",op,
                    sb.cases_by_op[op],sb.cases_by_op[op]-sb.failures_by_op[op],sb.failures_by_op[op]),UVM_NONE)
            end
            `uvm_info("RESULT",$sformatf("types=%0d cases=%0d passed=%0d failed=%0d",
                sb.cases_by_op.num(),sb.checked,sb.checked-sb.failed,sb.failed),UVM_NONE)
            phase.drop_objection(this);
        endtask
    endclass

    class divider_test extends uvm_test;
        `uvm_component_utils(divider_test)
        virtual cpu_bus bus;
        int checked, failed;
        function new(string name,uvm_component parent); super.new(name,parent); endfunction
        task check_div(bit[31:0] a,b);
            bit[31:0] q,r;
            int cycles;
            q=32'hffffffff; r=a;
            if(b!=0) begin q=a/b; r=a%b; end
            @(negedge bus.clk); #1;
            bus.dividend=a; bus.divisor=b; bus.div_start=1;
            @(negedge bus.clk); #1; bus.div_start=0;
            while(bus.div_done!==1 && cycles<40) begin @(negedge bus.clk); #1; cycles++; end
            checked++;
            if(bus.div_done!==1 || bus.div_busy!==0 || bus.quotient!==q || bus.remainder!==r) begin
                failed++;
                `uvm_error("DIVIDER",$sformatf("%h / %h expected=%h,%h actual=%h,%h done=%b",
                    a,b,q,r,bus.quotient,bus.remainder,bus.div_done))
            end
        endtask
        task run_phase(uvm_phase phase);
            phase.raise_objection(this);
            if(!uvm_config_db#(virtual cpu_bus)::get(this,"","bus",bus)) `uvm_fatal("BUS","Missing cpu_bus")
            repeat(3) @(negedge bus.clk); #1; bus.reset=0;
            check_div(13,3); check_div(3,13); check_div(0,3); check_div(32'hffffffff,7);
            check_div(32'h80000000,1); check_div(32'h81234567,0); check_div(0,0);
            `uvm_info("RESULT",$sformatf("divider cases=%0d passed=%0d failed=%0d",checked,checked-failed,failed),UVM_NONE)
            phase.drop_objection(this);
        endtask
    endclass
endpackage
